import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/core/l10n/app_l10n.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/core/launcher/car_launcher_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/core/theme/app_theme.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/core/theme/theme_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/android_auto/models/open_headunit_models.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/android_auto/providers/open_headunit_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/android_auto/screens/android_auto_hub_screen.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/android_auto/widgets/aa_animated_tbt_widget.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/android_auto/widgets/aa_call_overlay_banner.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/android_auto/widgets/aa_turn_by_turn_banner.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/auth_profile/models/pilot_profile.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/cloud_sync_fcm/blackbox_realtime_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/cloud_sync_fcm/fcm_notification_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/cockpit_dashboard/cockpit_dashboard_screen.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/cockpit_dashboard/widgets/cabin_apps_drawer_sheet.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/cockpit_dashboard/widgets/cockpit_modular_cards.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/cockpit_dashboard/widgets/launcher_dock_widget.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/map_track/map_providers.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/multimedia/multimedia_hub_screen.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/multimedia/multimedia_spectrum_widget.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/multimedia/speed_auto_volume_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/rs_monitor/providers/rs_driving_eco_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/rs_monitor/providers/rs_readout_slots_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/rs_monitor/providers/rs_trip_session_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/rs_monitor/screens/rs_monitor_workspace.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/rs_monitor/services/tactile_sound_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/rs_monitor/widgets/rs_retro_widgets.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/sensors/g_force_sensor_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/settings/models/app_settings_models.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/settings/providers/app_settings_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/telemetry/models/obd_telemetry_frame.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/telemetry/providers/telemetry_providers.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/telemetry/providers/vehicle_speed_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/telemetry/services/cabin_audio_alert_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/telemetry/services/elm327_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/vehicle_garage/models/vehicle_garage_models.dart';

class _TestGForceNotifier extends GForceSensorNotifier {
  @override
  GForceTelemetryState build() => const GForceTelemetryState();
}

class _TestTrackMapNotifier extends TrackMapTelemetryNotifier {
  @override
  TrackMapTelemetryState build() => const TrackMapTelemetryState(
        currentGpsPosition: LatLng(20.6597, -103.3496),
      );
}

class _RecordingBinaryMessenger extends BinaryMessenger {
  final List<(String channel, ByteData? message)> forwarded = [];

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    forwarded.add((channel, message));
    return Future<ByteData?>.value(null);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) {}

  @override
  // ignore: override_on_non_overriding_member
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    ui.PlatformMessageResponseCallback? callback,
  ) async {}
}

void main() {
  group('1. Parser OBD-II KWP2000 (ECU Siemens Sirius 34 - F4R 736)', () {
    test(
        'Decodifica RPM (PID 010C), Velocidad (010D), TPS (0111) y Temp (0105)',
        () {
      expect(Sirius34KwpParser.parseRpm('410C6978'), equals(6750.0));
      expect(Sirius34KwpParser.parseSpeedKmh('410DB4'), equals(180));
      expect(
          Sirius34KwpParser.parseThrottleTps('4111FF'), closeTo(100.0, 0.01));
      expect(
          Sirius34KwpParser.parseTemperatureC('410582', '4105'), equals(90.0));
      expect(Sirius34KwpParser.parseRpm('BUS INIT: OK 41 0C 0D AC'),
          equals(875.0));
      expect(
          Sirius34KwpParser.parseMode03Dtcs('43 00 00 00 00 00 00'), isEmpty);
      expect(Sirius34KwpParser.parseMode03Dtcs('NO DATA'), isEmpty);
    });

    test(
        'Fidelidad mecánica Shift-Light OEM y personalizada (VehicleEngineConfig)',
        () {
      final coldFrame = ObdTelemetryFrame.initial().copyWith(
        coolantTempC: 68.0,
        rpm: 5100.0,
      );
      expect(coldFrame.isEngineColdFor(VehicleEngineConfig.oemF4r736), isTrue);
      expect(
        coldFrame.shiftLightStageFor(VehicleEngineConfig.oemF4r736),
        equals(ShiftLightStage.coldProtectionWarning),
      );

      final warmGreenShiftFrame = ObdTelemetryFrame.initial().copyWith(
        coolantTempC: 89.0,
        rpm: 6850.0,
      );
      expect(
        warmGreenShiftFrame.isEngineColdFor(VehicleEngineConfig.oemF4r736),
        isFalse,
      );
      expect(
        warmGreenShiftFrame.shiftLightStageFor(VehicleEngineConfig.oemF4r736),
        equals(ShiftLightStage.optimalGreenShift),
      );

      final fuelCutFrame = warmGreenShiftFrame.copyWith(rpm: 7260.0);
      expect(
        fuelCutFrame.shiftLightStageFor(VehicleEngineConfig.oemF4r736),
        equals(ShiftLightStage.fuelCutLimiterFlash),
      );

      const customConfig = VehicleEngineConfig(
        coldTempThresholdC: 80.0,
        coldRpmLimit: 4500.0,
        vvtActivationRpm: 5000.0,
        shiftLightRpm: 6500.0,
        redlineRpm: 7000.0,
      );
      final borderTempFrame = ObdTelemetryFrame.initial().copyWith(
        coolantTempC: 77.0,
        rpm: 4600.0,
      );
      expect(borderTempFrame.isEngineColdFor(customConfig), isTrue);
      expect(
        borderTempFrame.shiftLightStageFor(customConfig),
        equals(ShiftLightStage.coldProtectionWarning),
      );

      final customWarmShift = ObdTelemetryFrame.initial().copyWith(
        coolantTempC: 85.0,
        rpm: 6600.0,
      );
      expect(customWarmShift.isVvtActiveFor(customConfig), isTrue);
      expect(
        customWarmShift.shiftLightStageFor(customConfig),
        equals(ShiftLightStage.optimalGreenShift),
      );
      expect(
        customWarmShift.copyWith(rpm: 7050.0).shiftLightStageFor(customConfig),
        equals(ShiftLightStage.fuelCutLimiterFlash),
      );
    });
  });

  group('2. Reglas de Firebase Auth & Perfil del Piloto', () {
    test(
        'Habilita edición de avatar solo para proveedor password y valida gate de verificación',
        () {
      final emailPilot = PilotProfile(
        uid: 'u1',
        email: 'piloto@renaultsport.fr',
        displayName: 'Piloto Email',
        chassisNumber: 'VF1CB1N0F31040172',
        avatarUrl: 'https://example.com/a.jpg',
        emailVerified: false,
        providerIds: const <String>['password'],
        lastSyncedAt: DateTime.now(),
      );

      expect(emailPilot.canEditAvatar, isTrue);
      expect(emailPilot.requiresEmailVerificationGate, isTrue);

      final googlePilot = emailPilot.copyWith(
        providerIds: const <String>['google.com'],
        emailVerified: true,
      );
      expect(googlePilot.canEditAvatar, isFalse);
      expect(
        googlePilot.providerBadgeLabel,
        anyOf('Foto vinculada a proveedor', 'Photo linked to provider'),
      );

      final githubPilot = emailPilot.copyWith(
        providerIds: const <String>['github.com'],
        emailVerified: true,
      );
      expect(githubPilot.canEditAvatar, isFalse);
      expect(
        githubPilot.providerBadgeLabel,
        anyOf('Foto vinculada a proveedor', 'Photo linked to provider'),
      );
    });
  });

  group('3. Garage F4R: Combustible km/L y serialización JSON', () {
    test('Calcula rendimiento último, promedio, litros, gasto y costo/km', () {
      final summary = FuelEfficiencySummary.fromLogs(<FuelLogEntry>[
        FuelLogEntry(
          id: 'f1',
          date: DateTime(2026, 12, 1),
          odometerKm: 148000,
          liters: 40.0,
          totalCostMxn: 1000.0,
          fullTank: true,
        ),
        FuelLogEntry(
          id: 'f2',
          date: DateTime(2026, 12, 4),
          odometerKm: 148400,
          liters: 40.0,
          totalCostMxn: 1000.0,
          fullTank: true,
        ),
        FuelLogEntry(
          id: 'f3',
          date: DateTime(2026, 12, 7),
          odometerKm: 148760,
          liters: 30.0,
          totalCostMxn: 750.0,
          fullTank: true,
        ),
      ]);

      expect(summary.perEntryKmPerLiter['f2'], closeTo(10.0, 0.01));
      expect(summary.perEntryKmPerLiter['f3'], closeTo(12.0, 0.01));
      expect(summary.lastKmPerLiter, closeTo(12.0, 0.01));
      expect(summary.averageKmPerLiter, closeTo(760.0 / 70.0, 0.01));
      expect(summary.totalLiters, closeTo(110.0, 0.01));
      expect(summary.totalFuelSpentMxn, closeTo(2750.0, 0.01));
      expect(summary.costPerKmMxn, closeTo(1750.0 / 760.0, 0.01));
    });

    test(
        'Serializa y deserializa VehicleEngineConfig, MaintenanceLogEntry y FuelLogEntry',
        () {
      const cfg = VehicleEngineConfig(
        vehicleName: 'Clio 172 Cup',
        plateOrVin: 'RS-172',
        coldTempThresholdC: 78.0,
        coldRpmLimit: 4800.0,
        vvtActivationRpm: 5200.0,
        shiftLightRpm: 6600.0,
        redlineRpm: 7200.0,
      );
      final restoredCfg = VehicleEngineConfig.fromJson(cfg.toJson());
      expect(restoredCfg, equals(cfg));

      final mnt = MaintenanceLogEntry(
        id: 'm1',
        category: MaintenanceCategory.oil,
        title: 'Motul 8100 X-cess 5W40',
        odometerKm: 148500,
        date: DateTime(2026, 12, 5, 10, 30),
        notes: 'Con filtro Purflux',
        costMxn: 1850,
      );
      final restoredMnt = MaintenanceLogEntry.fromJson(mnt.toJson());
      expect(restoredMnt.id, equals('m1'));
      expect(restoredMnt.category, equals(MaintenanceCategory.oil));
      expect(restoredMnt.odometerKm, equals(148500));
      expect(restoredMnt.costMxn, equals(1850));

      final fuel = FuelLogEntry(
        id: 'fl1',
        date: DateTime(2026, 12, 6, 18, 0),
        odometerKm: 148760,
        liters: 38.5,
        totalCostMxn: 980,
        fullTank: true,
        notes: '93 octanos',
      );
      final restoredFuel = FuelLogEntry.fromJson(fuel.toJson());
      expect(restoredFuel.id, equals('fl1'));
      expect(restoredFuel.liters, equals(38.5));
      expect(restoredFuel.fullTank, isTrue);
    });
  });

  group(
      '4. Alertas audibles en cabina (Shift-Light, sobrecalentamiento y voltaje bajo)',
      () {
    test('Dispara tono Shift-Light verde, corte doble, y respeta cooldowns',
        () {
      final evaluator = CabinAudioAlertEvaluator();
      const settings = CabinAudioAlertSettings();
      final t0 = DateTime(2026, 12, 7, 12, 0, 0);

      final shiftFrame = ObdTelemetryFrame.initial().copyWith(
        coolantTempC: 88.0,
        batteryVolts: 14.1,
        rpm: 6850.0,
      );

      final firstAction = evaluator.evaluate(
        frame: shiftFrame,
        engineConfig: VehicleEngineConfig.oemF4r736,
        settings: settings,
        now: t0,
      );
      expect(firstAction.tone?.frequencyHz, equals(1480));
      expect(firstAction.tone?.repeatCount, equals(1));
      expect(firstAction.voice, isNull);

      final throttledAction = evaluator.evaluate(
        frame: shiftFrame,
        engineConfig: VehicleEngineConfig.oemF4r736,
        settings: settings,
        now: t0.add(const Duration(milliseconds: 200)),
      );
      expect(throttledAction.isEmpty, isTrue);

      final limiterAction = evaluator.evaluate(
        frame: shiftFrame.copyWith(rpm: 7300.0),
        engineConfig: VehicleEngineConfig.oemF4r736,
        settings: settings,
        now: t0.add(const Duration(milliseconds: 250)),
      );
      expect(limiterAction.tone?.frequencyHz, equals(2150));
      expect(limiterAction.tone?.repeatCount, equals(2));
    });

    test(
        'Dispara voz urgente por sobrecalentamiento o voltaje bajo e ignora 0V desconectado',
        () {
      final evaluator = CabinAudioAlertEvaluator();
      const settings = CabinAudioAlertSettings();
      final t0 = DateTime(2026, 12, 7, 12, 5, 0);

      final disconnectedVolts = ObdTelemetryFrame.initial().copyWith(
        coolantTempC: 85.0,
        batteryVolts: 0.0,
        rpm: 900.0,
      );
      expect(
        evaluator
            .evaluate(
              frame: disconnectedVolts,
              engineConfig: VehicleEngineConfig.oemF4r736,
              settings: settings,
              now: t0,
            )
            .isEmpty,
        isTrue,
      );

      final lowVolts = disconnectedVolts.copyWith(batteryVolts: 11.4);
      final lowVoltAction = evaluator.evaluate(
        frame: lowVolts,
        engineConfig: VehicleEngineConfig.oemF4r736,
        settings: settings,
        now: t0.add(const Duration(seconds: 1)),
      );
      expect(lowVoltAction.tone?.frequencyHz, equals(760));
      expect(lowVoltAction.voice?.message, contains('11.4 voltios'));
      expect(lowVoltAction.voice?.urgent, isFalse);

      final overheat =
          lowVolts.copyWith(coolantTempC: 105.0, batteryVolts: 13.8);
      final overheatAction = evaluator.evaluate(
        frame: overheat,
        engineConfig: VehicleEngineConfig.oemF4r736,
        settings: settings,
        now: t0.add(const Duration(seconds: 2)),
      );
      expect(overheatAction.tone?.frequencyHz, equals(1050));
      expect(overheatAction.voice?.message, contains('105 grados'));
      expect(overheatAction.voice?.urgent, isTrue);

      final overheatCooldown = evaluator.evaluate(
        frame: overheat,
        engineConfig: VehicleEngineConfig.oemF4r736,
        settings: settings,
        now: t0.add(const Duration(seconds: 10)),
      );
      expect(overheatCooldown.isEmpty, isTrue);

      final restoredSettings =
          CabinAudioAlertSettings.fromJson(settings.toJson());
      expect(restoredSettings, equals(settings));
    });
  });

  group('5. Ajustes, Tarjetas Modulares y Auto-Detección de Hardware', () {
    test('Presets y serialización de CockpitLayoutConfig y AppSettingsState',
        () {
      expect(
        CockpitLayoutConfig.classicRs.activeSideCards,
        equals(const <CockpitCardType>[
          CockpitCardType.gForce,
          CockpitCardType.miniMap,
        ]),
      );
      expect(
        CockpitLayoutConfig.maxPerformanceFullCluster.activeSideCards,
        isEmpty,
      );
      const singleCard = CockpitLayoutConfig(
        topSideCard: CockpitCardType.mediaControl,
        bottomSideCard: CockpitCardType.none,
      );
      expect(
        singleCard.activeSideCards,
        equals(const <CockpitCardType>[CockpitCardType.mediaControl]),
      );
      expect(
        singleCard.swapped(),
        equals(
          const CockpitLayoutConfig(
            topSideCard: CockpitCardType.none,
            bottomSideCard: CockpitCardType.mediaControl,
          ),
        ),
      );

      const original = AppSettingsState(
        performanceMode: true,
        tachometer30FpsCap: false,
        miniMap2dLite: false,
        volumeControlMode: VolumeControlMode.headunitHybrid,
        keepScreenOnMode: KeepScreenOnMode.always,
        cockpitLayout: CockpitLayoutConfig.headUnitNoImu,
        hasCustomPerformanceSetting: true,
        hasCustomCockpitLayout: true,
      );

      expect(original.effectiveDisableHeavyEffects, isTrue);
      expect(original.effective30FpsCap, isTrue);
      expect(original.effectiveMiniMap2dLite, isTrue);

      final restored = AppSettingsState.fromJson(original.toJson());
      expect(restored.performanceMode, isTrue);
      expect(
        restored.volumeControlMode,
        equals(VolumeControlMode.headunitHybrid),
      );
      expect(restored.keepScreenOnMode, equals(KeepScreenOnMode.always));
      expect(
        restored.cockpitLayout,
        equals(CockpitLayoutConfig.headUnitNoImu),
      );
      expect(restored.hasCustomPerformanceSetting, isTrue);
      expect(restored.hasCustomCockpitLayout, isTrue);
    });

    test(
        'Auto-adapta rendimiento y tarjetas según sensores y plataforma detectada',
        () {
      const chineseHeadUnitNoImu = DeviceHardwareProfile(
        hasAccelerometer: false,
        hasGyroscope: false,
        isVolumeFixed: true,
        detectedPlatform: 'fyt',
        isHeadUnit: true,
        loaded: true,
      );
      final headUnitDefaults = chineseHeadUnitNoImu.recommendedDefaults();
      expect(headUnitDefaults.performanceMode, isTrue);
      expect(
        headUnitDefaults.layout,
        equals(CockpitLayoutConfig.headUnitNoImu),
      );
      expect(
        headUnitDefaults.layout.containsCard(CockpitCardType.gForce),
        isFalse,
      );

      const standardPhoneOrTablet = DeviceHardwareProfile(
        hasAccelerometer: true,
        hasGyroscope: true,
        isVolumeFixed: false,
        detectedPlatform: 'standard_android',
        isHeadUnit: false,
        loaded: true,
      );
      final phoneDefaults = standardPhoneOrTablet.recommendedDefaults();
      expect(phoneDefaults.performanceMode, isFalse);
      expect(phoneDefaults.layout, equals(CockpitLayoutConfig.classicRs));
    });
  });

  group('6. Localización ES/EN, Car Launcher y Navegación v2.5.0', () {
    test('Resuelve idioma automático Español/Inglés y selecciona textos', () {
      expect(AppL10n.resolveLocale(const Locale('es')),
          equals(const Locale('es')));
      expect(
        AppL10n.resolveLocale(const Locale('es', 'MX')),
        equals(const Locale('es')),
      );
      expect(AppL10n.resolveLocale(const Locale('en')),
          equals(const Locale('en')));
      expect(
        AppL10n.resolveLocale(const Locale('en', 'US')),
        equals(const Locale('en')),
      );
      expect(AppL10n.resolveLocale(const Locale('fr')),
          equals(const Locale('en')));
      expect(AppL10n.resolveLocale(null), equals(const Locale('en')));

      const es = AppL10n(Locale('es'));
      const en = AppL10n(Locale('en'));
      expect(es.isEs, isTrue);
      expect(en.isEs, isFalse);
      expect(es.pick('Ajustes', 'Settings'), equals('Ajustes'));
      expect(en.pick('Ajustes', 'Settings'), equals('Settings'));
    });

    test('Car Launcher inicia sin apps fijas por defecto', () {
      const state = CabinLauncherState();
      expect(state.favoritePackages, isEmpty);
      expect(state.installedApps, isEmpty);
    });

    test('Dock ubica BLACKBOX a la derecha de ECU y a la izquierda de AJUSTES',
        () {
      expect(
        CockpitSectionTab.values,
        equals(const <CockpitSectionTab>[
          CockpitSectionTab.cockpitHud,
          CockpitSectionTab.multimediaHub,
          CockpitSectionTab.androidAuto,
          CockpitSectionTab.trackMapGps,
          CockpitSectionTab.digitalGarage,
          CockpitSectionTab.ecuDiagnostics,
          CockpitSectionTab.blackboxCloud,
          CockpitSectionTab.settingsHub,
        ]),
      );
    });

    test(
        'Navegación de Ajustes reinicia a vista principal al salir/reingresar y Atrás retrocede por historial',
        () {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final tabNotifier = container.read(cockpitTabProvider.notifier);
      expect(container.read(cockpitTabProvider),
          equals(CockpitSectionTab.cockpitHud));
      expect(tabNotifier.handleBackNavigation(), isFalse);

      tabNotifier.selectTab(CockpitSectionTab.multimediaHub);
      tabNotifier.openSettingsCategory(SettingsCategory.vehicleEngine);
      expect(container.read(cockpitTabProvider),
          equals(CockpitSectionTab.settingsHub));
      expect(
        container.read(selectedSettingsCategoryProvider),
        equals(SettingsCategory.vehicleEngine),
      );
      expect(container.read(settingsMobileDetailOpenProvider), isTrue);

      // Salir de Ajustes mediante una tarjeta inferior debe limpiar el submenú abierto.
      tabNotifier.selectTab(CockpitSectionTab.digitalGarage);
      expect(container.read(settingsMobileDetailOpenProvider), isFalse);
      expect(
        container.read(selectedSettingsCategoryProvider),
        equals(SettingsCategory.accountUpdates),
      );

      // Re-tocar Ajustes en el dock mantiene o restaura la pantalla principal de Ajustes.
      tabNotifier.selectTab(CockpitSectionTab.settingsHub);
      expect(container.read(settingsMobileDetailOpenProvider), isFalse);
      expect(
        container.read(selectedSettingsCategoryProvider),
        equals(SettingsCategory.accountUpdates),
      );

      // El botón Atrás retrocede por el historial: AJUSTES -> GARAGE -> AJUSTES -> MULTIMEDIA -> COCKPIT -> false.
      expect(tabNotifier.handleBackNavigation(), isTrue);
      expect(container.read(cockpitTabProvider),
          equals(CockpitSectionTab.digitalGarage));

      expect(tabNotifier.handleBackNavigation(), isTrue);
      expect(container.read(cockpitTabProvider),
          equals(CockpitSectionTab.settingsHub));

      expect(tabNotifier.handleBackNavigation(), isTrue);
      expect(container.read(cockpitTabProvider),
          equals(CockpitSectionTab.multimediaHub));

      expect(tabNotifier.handleBackNavigation(), isTrue);
      expect(container.read(cockpitTabProvider),
          equals(CockpitSectionTab.cockpitHud));

      expect(tabNotifier.handleBackNavigation(), isFalse);
    });

    test(
        'Alertas audibles en cabina generan locuciones en inglés con isSpanish: false',
        () {
      final evaluator = CabinAudioAlertEvaluator();
      const settings = CabinAudioAlertSettings();
      final t0 = DateTime(2026, 12, 8, 12, 0, 0);

      final lowVolts = ObdTelemetryFrame.initial().copyWith(
        coolantTempC: 85.0,
        batteryVolts: 11.4,
        rpm: 1200.0,
      );
      final lowVoltAction = evaluator.evaluate(
        frame: lowVolts,
        engineConfig: VehicleEngineConfig.oemF4r736,
        settings: settings,
        now: t0,
        isSpanish: false,
      );
      expect(lowVoltAction.voice?.message, contains('11.4 volts'));

      final overheat =
          lowVolts.copyWith(coolantTempC: 105.0, batteryVolts: 13.8);
      final overheatAction = evaluator.evaluate(
        frame: overheat,
        engineConfig: VehicleEngineConfig.oemF4r736,
        settings: settings,
        now: t0.add(const Duration(seconds: 2)),
        isSpanish: false,
      );
      expect(overheatAction.voice?.message, contains('105 degrees'));
    });
  });

  group(
      '7. Mejoras v2.6.0 (Tema Auto, Odómetro ECU/GPS, Track Polyline, 0-100 y Combustible)',
      () {
    test(
        'Tema por defecto es ThemeMode.system y Cuenta encabeza la lista de Ajustes',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), equals(ThemeMode.system));
      expect(SettingsCategory.values.first,
          equals(SettingsCategory.accountUpdates));
      expect(
        container.read(selectedSettingsCategoryProvider),
        equals(SettingsCategory.accountUpdates),
      );
    });

    test('Parser ECU decodifica PID 01A6 (odómetro), PID 0131 y marcha JC5-129',
        () {
      expect(
        Sirius34KwpParser.parseOdometerKm('41 A6 00 1E 84 80'),
        equals(200000.0),
      );
      expect(
        Sirius34KwpParser.parseDistanceSinceCodesClearedKm('41 31 01 F4'),
        equals(500),
      );
      expect(
        Sirius34KwpParser.estimateGearJc5129(3000.0, 64),
        equals(3),
      );
      expect(Sirius34KwpParser.estimateGearJc5129(850.0, 0), equals(0));
    });

    test(
        'Polilínea de Track mantiene puntos recientes tras >300 pasos y filtra saltos irreales',
        () {
      var points = <LatLng>[];
      const baseLat = 20.6597;
      const baseLng = -103.3496;

      // 350 avances secuenciales de ~11m c/u (~0.0001° lat): no debe truncar la cabeza y quedar recto al #300
      for (var i = 0; i < 350; i++) {
        points = TrackMapTelemetryNotifier.appendRoutePoint(
          points,
          LatLng(baseLat + (i * 0.0001), baseLng),
        );
      }
      expect(points.length, equals(350));

      // Jitter < 3m se ignora
      final afterJitter = TrackMapTelemetryNotifier.appendRoutePoint(
        points,
        LatLng(points.last.latitude + 0.000005, points.last.longitude),
      );
      expect(afterJitter.length, equals(350));

      // Teletransporte > 150m se descarta
      final afterJump = TrackMapTelemetryNotifier.appendRoutePoint(
        points,
        LatLng(points.last.latitude + 0.01, points.last.longitude),
      );
      expect(afterJump.length, equals(350));
    });

    test(
        'Cronómetro automático 0-100 arma, mide split 0-60 y guarda resultado en Blackbox sin depender de TPS',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final sprint = container.read(zeroToHundredSprintProvider.notifier);
      final t0 = DateTime(2026, 12, 8, 12, 0, 0);

      // 1. Detenido <= 2.5 km/h arma el cronómetro
      sprint.ingestSpeedSample(0.0, now: t0, isObd: true);
      expect(
        container.read(zeroToHundredSprintProvider).phase,
        equals(ZeroToHundredPhase.armedReady),
      );

      // 2. Arranca > 4.0 km/h
      sprint.ingestSpeedSample(
        8.0,
        now: t0.add(const Duration(milliseconds: 200)),
        isObd: true,
      );
      expect(
        container.read(zeroToHundredSprintProvider).phase,
        equals(ZeroToHundredPhase.running),
      );

      // 3. Alcanza 60 km/h a los 3.10s del lanzamiento
      sprint.ingestSpeedSample(
        62.0,
        now: t0.add(const Duration(milliseconds: 3300)),
        isObd: true,
      );
      expect(
        container.read(zeroToHundredSprintProvider).zeroToSixtySec,
        closeTo(3.10, 0.02),
      );

      // 4. Alcanza 100 km/h a los 7.45s del lanzamiento
      sprint.ingestSpeedSample(
        102.0,
        now: t0.add(const Duration(milliseconds: 7650)),
        isObd: true,
      );
      final completed = container.read(zeroToHundredSprintProvider);
      expect(completed.phase, equals(ZeroToHundredPhase.completed));
      expect(completed.lastCompletedSec, closeTo(7.45, 0.02));
      expect(completed.bestZeroToHundredSec, closeTo(7.45, 0.02));
      expect(
        container.read(telemetrySessionStatsProvider).bestZeroToHundredSec,
        closeTo(7.45, 0.02),
      );
    });

    test(
        'Odómetro automático usa solo OBD2/Manual e ignora GPS; sincroniza con PIDs ECU 01A6/0131',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_vehicle_odometer_source': 'gps',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final fcm = container.read(fcmTopicsProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(container.read(fcmTopicsProvider).odometerSource,
          equals(OdometerSource.manual));

      await fcm.updateVehicleOdometerKm(150000.0);
      final t0 = DateTime(2026, 12, 8, 12, 0, 0);

      // Muestra OBD2 avanza odómetro total
      await fcm.addDrivenDistanceKm(
        1.5,
        source: OdometerSource.obdSpeed,
        now: t0,
      );
      expect(container.read(fcmTopicsProvider).vehicleOdometerKm,
          closeTo(150001.5, 0.001));
      expect(container.read(fcmTopicsProvider).odometerSource,
          equals(OdometerSource.obdSpeed));

      // Muestras GPS nunca deben sumar al odómetro total (ni inmediato ni tras > 10s)
      await fcm.addDrivenDistanceKm(
        0.8,
        source: OdometerSource.gps,
        now: t0.add(const Duration(seconds: 4)),
      );
      await fcm.addDrivenDistanceKm(
        0.5,
        source: OdometerSource.gps,
        now: t0.add(const Duration(seconds: 30)),
      );
      expect(container.read(fcmTopicsProvider).vehicleOdometerKm,
          closeTo(150001.5, 0.001));
      expect(container.read(fcmTopicsProvider).odometerSource,
          equals(OdometerSource.obdSpeed));

      // PID 01A6 absoluto adopta valor mayor de la ECU
      await fcm.syncOdometerFromEcuAbsolute(150120.5, now: t0);
      expect(container.read(fcmTopicsProvider).vehicleOdometerKm,
          closeTo(150120.5, 0.001));
      expect(container.read(fcmTopicsProvider).odometerSource,
          equals(OdometerSource.ecuAbsolute));

      // PID 0131 se ignora durante ventana autoritativa de 120s tras 01A6 y luego suma deltas positivos
      final afterEcuWindow = t0.add(const Duration(seconds: 130));
      await fcm.ingestEcuDistanceSinceClearKm(500, now: afterEcuWindow);
      await fcm.ingestEcuDistanceSinceClearKm(512, now: afterEcuWindow);
      expect(container.read(fcmTopicsProvider).vehicleOdometerKm,
          closeTo(150132.5, 0.001));
      expect(container.read(fcmTopicsProvider).odometerSource,
          equals(OdometerSource.ecuPid31));
    });

    test(
        'Combustible v2.6 agrega cargas parciales entre llenos y estima autonomía restante del tanque',
        () {
      final summary = FuelEfficiencySummary.fromLogs(
        <FuelLogEntry>[
          FuelLogEntry(
            id: 'f1',
            date: DateTime(2026, 12, 1),
            odometerKm: 100000,
            liters: 45.0,
            totalCostMxn: 1125.0,
            fullTank: true,
            fuelGrade: '93',
            station: 'Shell',
          ),
          FuelLogEntry(
            id: 'f2',
            date: DateTime(2026, 12, 3),
            odometerKm: 100180,
            liters: 15.0,
            totalCostMxn: 390.0,
            fullTank: false,
            fuelGrade: '93',
          ),
          FuelLogEntry(
            id: 'f3',
            date: DateTime(2026, 12, 6),
            odometerKm: 100400,
            liters: 25.0,
            totalCostMxn: 650.0,
            fullTank: true,
            fuelGrade: '93',
          ),
        ],
        tankCapacityLiters: 50.0,
        currentOdometerKm: 100500.0,
        now: DateTime(2026, 12, 8),
      );

      // 400 km / (15 L parcial + 25 L lleno) = 10.0 km/L
      expect(summary.perEntryKmPerLiter['f3'], closeTo(10.0, 0.01));
      expect(summary.averageKmPerLiter, closeTo(10.0, 0.01));
      expect(summary.bestKmPerLiter, closeTo(10.0, 0.01));
      expect(summary.worstKmPerLiter, closeTo(10.0, 0.01));
      expect(summary.costPerKmMxn, closeTo((390.0 + 650.0) / 400.0, 0.01));
      expect(summary.lastPricePerLiter, closeTo(26.0, 0.01));
      expect(summary.trendPoints.length, equals(1));
      expect(summary.estimatedFullTankRangeKm, closeTo(500.0, 0.01));
      // 100 km recorridos desde 100400 a 10 km/L = 10 L consumidos -> 40 L / 50 L = 0.80 -> 400 km
      expect(summary.estimatedFuelRemainingRatio, closeTo(0.80, 0.01));
      expect(summary.estimatedRemainingRangeKm, closeTo(400.0, 0.01));

      const cfg = VehicleEngineConfig(fuelTankCapacityLiters: 48.0);
      final restoredCfg = VehicleEngineConfig.fromJson(cfg.toJson());
      expect(restoredCfg.fuelTankCapacityLiters, equals(48.0));
    });
  });

  group(
      '8. R.S. Monitor, TripSession, Hold-3s Slots, Sonidos Táctiles y Drag Splits',
      () {
    test(
        'CockpitUiStyleNotifier alterna Moderno / R.S. Monitor, migra legacy renaultLcd y paletas están invertidas',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
          CockpitUiStyle.values,
          equals(<CockpitUiStyle>[
            CockpitUiStyle.modern,
            CockpitUiStyle.rsMonitor
          ]));
      expect(CockpitUiStyle.fromName('renaultLcd'),
          equals(CockpitUiStyle.rsMonitor));

      expect(RsRetroPalette.rsMonitorLight.bg,
          equals(RsRetroPalette.rsMonitor.ink));
      expect(RsRetroPalette.rsMonitorLight.ink,
          equals(RsRetroPalette.rsMonitor.bg));
      expect(RsRetroPalette.rsMonitorLight.useBezel, isFalse);

      expect(container.read(cockpitUiStyleProvider),
          equals(CockpitUiStyle.modern));
      await container.read(cockpitUiStyleProvider.notifier).cycleStyle();
      expect(container.read(cockpitUiStyleProvider),
          equals(CockpitUiStyle.rsMonitor));
      expect(container.read(cockpitUiStyleProvider).isRetroRs, isTrue);

      await container.read(cockpitUiStyleProvider.notifier).cycleStyle();
      expect(container.read(cockpitUiStyleProvider),
          equals(CockpitUiStyle.modern));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('rs_cockpit_ui_style_v1'), equals('modern'));
    });

    test('TactileSoundNotifier guarda preset y acota volumen 0..100', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(tactileSoundProvider.notifier);
      await notifier.setSound(TactileButtonSound.lcd);
      await notifier.setVolumePercent(140);

      final saved = container.read(tactileSoundProvider);
      expect(saved.sound, equals(TactileButtonSound.lcd));
      expect(saved.volumePercent, equals(100));

      await notifier.setVolumePercent(-10);
      expect(container.read(tactileSoundProvider).volumePercent, equals(0));
    });

    test(
        'TripSessionNotifier acumula promedios ponderados por tiempo, picos G y resetTrip',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
          obdTelemetryStreamProvider.overrideWith(
            (_) => const Stream<ObdTelemetryFrame>.empty(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final tripNotifier = container.read(tripSessionProvider.notifier);
      final t0 = DateTime(2026, 12, 8, 19, 0, 0);
      final frame1 = ObdTelemetryFrame.initial().copyWith(
        speedKmh: 60,
        rpm: 3000.0,
        coolantTempC: 88.0,
        batteryVolts: 14.1,
      );
      final frame2 = ObdTelemetryFrame.initial().copyWith(
        speedKmh: 120,
        rpm: 5000.0,
        coolantTempC: 92.0,
        batteryVolts: 13.7,
      );

      tripNotifier.ingestVehicleSample(frame1, now: t0);
      tripNotifier.ingestVehicleSample(frame2,
          now: t0.add(const Duration(seconds: 1)));

      final spdStat =
          container.read(tripSessionProvider).vehicleStats['speedKmh']!;
      expect(spdStat.min, equals(60.0));
      expect(spdStat.max, equals(120.0));
      expect(spdStat.average, closeTo(100.0, 0.1));

      tripNotifier.ingestGSample(
        const GForceTelemetryState(
            lateralG: 0.60, longitudinalG: 0.80, verticalG: 0.10),
        now: t0,
      );
      expect(container.read(tripSessionProvider).peakHorizontalG,
          closeTo(1.0, 0.01));

      tripNotifier.resetTrip(now: t0.add(const Duration(seconds: 5)));
      expect(container.read(tripSessionProvider).vehicleStats, isEmpty);
      expect(container.read(tripSessionProvider).peakHorizontalG, equals(0.0));
    });

    test(
        'RsReadoutSlotsNotifier persiste reemplazos de ranura y restaura Original',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final slots = container.read(rsReadoutSlotsProvider.notifier);
      expect(slots.resolveSlot('race_inst_1', RsMetricId.rpm),
          equals(RsMetricId.rpm));

      await slots.setSlot('race_inst_1', RsMetricId.batteryVolts);
      expect(
        slots.resolveSlot('race_inst_1', RsMetricId.rpm),
        equals(RsMetricId.batteryVolts),
      );

      await slots.resetSlot('race_inst_1');
      expect(slots.resolveSlot('race_inst_1', RsMetricId.rpm),
          equals(RsMetricId.rpm));
    });

    test(
        'Cronómetro extendido registra 0-30, 0-60, 0-100 y ⅛ / ¼ milla por integración trapezoidal',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final sprint = container.read(zeroToHundredSprintProvider.notifier);
      final t0 = DateTime(2026, 12, 8, 19, 10, 0);

      sprint.ingestSpeedSample(0.0, now: t0, isObd: true);
      expect(container.read(zeroToHundredSprintProvider).phase,
          equals(ZeroToHundredPhase.armedReady));

      // Lanzamiento constante ~36 m/s después de acelerar linealmente (~16s cubre > 402.34 m)
      sprint.ingestSpeedSample(10.0,
          now: t0.add(const Duration(seconds: 1)), isObd: true);
      sprint.ingestSpeedSample(40.0,
          now: t0.add(const Duration(seconds: 3)), isObd: true);
      sprint.ingestSpeedSample(70.0,
          now: t0.add(const Duration(seconds: 5)), isObd: true);
      sprint.ingestSpeedSample(105.0,
          now: t0.add(const Duration(seconds: 8)), isObd: true);
      sprint.ingestSpeedSample(140.0,
          now: t0.add(const Duration(seconds: 12)), isObd: true);
      sprint.ingestSpeedSample(155.0,
          now: t0.add(const Duration(seconds: 15)), isObd: true);
      sprint.ingestSpeedSample(165.0,
          now: t0.add(const Duration(seconds: 18)), isObd: true);

      final state = container.read(zeroToHundredSprintProvider);
      expect(state.phase, equals(ZeroToHundredPhase.completed));
      expect(state.zeroToThirtySec, isNotNull);
      expect(state.zeroToSixtySec, isNotNull);
      expect(state.lastCompletedSec, closeTo(7.0, 0.05));
      expect(state.eighthMileSec, isNotNull);
      expect(state.quarterMileSec, isNotNull);
      expect(state.quarterMileSec!, greaterThan(state.eighthMileSec!));
    });

    test(
        'RsMetricCatalog usa velocidad GPS cuando OBD reporta 0 km/h y estima marcha JC5-129',
        () {
      const l10n = AppL10n(Locale('es'));
      const track = TrackMapTelemetryState(
        currentGpsPosition: LatLng(20.6597, -103.3496),
        hasRealGpsFix: true,
        currentSpeedMps: 20.0, // 72.0 km/h GPS real
      );
      final frameNoObdSpeed =
          ObdTelemetryFrame.initial(isSimulator: false).copyWith(
        rpm: 3730.0,
        speedKmh: 0,
        estimatedGear: 0,
      );

      final speedEval = RsMetricCatalog.evaluate(
        metric: RsMetricId.speedKmh,
        frame: frameNoObdSpeed,
        obdActive: true,
        gState: const GForceTelemetryState(),
        sprint: const ZeroToHundredSprintState(),
        trip: TripSessionState.initial(),
        track: track,
        l10n: l10n,
      );
      expect(speedEval.available, isTrue);
      expect(speedEval.numericValue, closeTo(72.0, 0.1));
      expect(speedEval.valueText, equals('72'));
      expect(speedEval.sourceLabel, equals('GPS'));

      // 72 km/h / 3.73 = 19.3 km/h per 1000 RPM -> 3ra marcha JC5-129
      final gearEval = RsMetricCatalog.evaluate(
        metric: RsMetricId.gear,
        frame: frameNoObdSpeed,
        obdActive: true,
        gState: const GForceTelemetryState(),
        sprint: const ZeroToHundredSprintState(),
        trip: TripSessionState.initial(),
        track: track,
        l10n: l10n,
      );
      expect(gearEval.available, isTrue);
      expect(gearEval.valueText, equals('3'));
      expect(gearEval.numericValue, equals(3.0));
      expect(Sirius34KwpParser.estimateGearJc5129(3500.0, 48), equals(2));
    });

    test(
        'TripSessionNotifier.ingestGpsSpeedKmh acumula sin OBD 010D y cede ante velocidad OBD real',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
          obdTelemetryStreamProvider.overrideWith(
            (_) => const Stream<ObdTelemetryFrame>.empty(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final tripNotifier = container.read(tripSessionProvider.notifier);
      final t0 = DateTime(2026, 12, 10, 12, 0, 0);

      tripNotifier.ingestGpsSpeedKmh(64.0, now: t0);
      // Frame con PID 010D en cero no debe borrar la media GPS reciente (< 3s)
      tripNotifier.ingestVehicleSample(
        ObdTelemetryFrame.initial().copyWith(rpm: 2800.0, speedKmh: 0),
        now: t0.add(const Duration(seconds: 1)),
      );
      tripNotifier.ingestGpsSpeedKmh(84.0,
          now: t0.add(const Duration(seconds: 2)));

      final gpsStat =
          container.read(tripSessionProvider).vehicleStats['speedKmh']!;
      expect(gpsStat.max, closeTo(84.0, 0.1));
      expect(gpsStat.average, greaterThan(64.0));

      // Al llegar velocidad OBD real > 0, GPS cede temporalmente
      tripNotifier.ingestVehicleSample(
        ObdTelemetryFrame.initial().copyWith(rpm: 4000.0, speedKmh: 110),
        now: t0.add(const Duration(seconds: 3)),
      );
      tripNotifier.ingestGpsSpeedKmh(40.0,
          now: t0.add(const Duration(seconds: 4)));
      final obdStat =
          container.read(tripSessionProvider).vehicleStats['speedKmh']!;
      expect(obdStat.max, equals(110.0));
      expect(obdStat.min, closeTo(64.0, 0.1));
    });

    test(
        'AppTheme adopta fuente VehicleLcdMatrix en estilos retro y proveedores de overlay/página funcionan',
        () {
      addTearDown(() => AppTheme.activeUiStyle = CockpitUiStyle.modern);
      AppTheme.activeUiStyle = CockpitUiStyle.rsMonitor;

      expect(
        AppTheme.telemetryNumericStyle(fontSize: 20, color: Colors.orange)
            .fontFamily,
        equals('VehicleLcdMatrix'),
      );
      expect(
        AppTheme.digitalDisplayStyle(fontSize: 20, color: Colors.orange)
            .fontFamily,
        equals('VehicleLcdMatrix'),
      );
      expect(
        AppTheme.renaultSportHeaderStyle(fontSize: 20, color: Colors.orange)
            .fontFamily,
        equals('VehicleLcdMatrix'),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(rsGForcesOverlayOpenProvider), isFalse);
      container.read(rsGForcesOverlayOpenProvider.notifier).open();
      expect(container.read(rsGForcesOverlayOpenProvider), isTrue);
      container.read(rsGForcesOverlayOpenProvider.notifier).close();
      expect(container.read(rsGForcesOverlayOpenProvider), isFalse);

      expect(
        container.read(rsCockpitPageProvider),
        equals(RsCockpitPageNotifier.instrumentsPage),
      );
      container
          .read(rsCockpitPageProvider.notifier)
          .selectPage(RsCockpitPageNotifier.ecoPage);
      expect(
        container.read(rsCockpitPageProvider),
        equals(RsCockpitPageNotifier.ecoPage),
      );
      container
          .read(rsCockpitPageProvider.notifier)
          .selectPage(RsCockpitPageNotifier.performancePage);
      expect(
        container.read(rsCockpitPageProvider),
        equals(RsCockpitPageNotifier.performancePage),
      );
      expect(
        container.read(cockpitClusterPageProvider),
        equals(CockpitClusterPage.rpmOnly),
      );
    });

    test(
        'cockpitBarsHiddenProvider y showMultimediaVolumeBar gestionan pantalla completa y visibilidad de barra de volumen',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(cockpitBarsHiddenProvider), isFalse);
      container.read(cockpitBarsHiddenProvider.notifier).toggle();
      expect(container.read(cockpitBarsHiddenProvider), isTrue);
      container.read(cockpitBarsHiddenProvider.notifier).show();
      expect(container.read(cockpitBarsHiddenProvider), isFalse);
      container.read(cockpitBarsHiddenProvider.notifier).setHidden(true);
      expect(container.read(cockpitBarsHiddenProvider), isTrue);

      const initialSettings = AppSettingsState();
      expect(initialSettings.showMultimediaVolumeBar, isTrue);
      final restored = AppSettingsState.fromJson(
        initialSettings.copyWith(showMultimediaVolumeBar: false).toJson(),
      );
      expect(restored.showMultimediaVolumeBar, isFalse);

      await container
          .read(appSettingsProvider.notifier)
          .setShowMultimediaVolumeBar(false);
      expect(
        container.read(appSettingsProvider).showMultimediaVolumeBar,
        isFalse,
      );
      final prefs = await SharedPreferences.getInstance();
      final decoded = prefs.getString('rs_app_settings_v1');
      expect(decoded, contains('"showMultimediaVolumeBar":false'));
    });

    test(
        'R.S. Monitor switchTheme y chipTheme garantizan contraste de thumb/track/label en oscuro y claro naranja',
        () {
      for (final entry in <(ThemeData, RsRetroPalette)>[
        (AppTheme.rsMonitorTheme, RsRetroPalette.rsMonitor),
        (AppTheme.rsMonitorLightTheme, RsRetroPalette.rsMonitorLight),
      ]) {
        final theme = entry.$1;
        final palette = entry.$2;
        final sw = theme.switchTheme;

        for (final states in <Set<WidgetState>>[
          <WidgetState>{WidgetState.selected},
          <WidgetState>{},
          <WidgetState>{WidgetState.selected, WidgetState.disabled},
          <WidgetState>{WidgetState.disabled},
        ]) {
          final thumb = sw.thumbColor!.resolve(states);
          final track = sw.trackColor!.resolve(states);
          expect(thumb, isNot(equals(track)));
        }

        expect(theme.chipTheme.selectedColor, equals(palette.inverseBg));
        final labelProp =
            theme.chipTheme.labelStyle! as WidgetStateProperty<TextStyle>;
        expect(
          labelProp.resolve(<WidgetState>{WidgetState.selected}).color,
          equals(palette.inverseFg),
        );
        expect(
          labelProp.resolve(<WidgetState>{}).color,
          equals(palette.ink),
        );
      }
    });

    test(
        'RsMonitorColorsNotifier persiste colores RGB, genera paletas derivadas, invierte y restaura',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(rsMonitorColorsProvider.notifier);
      expect(
        container.read(rsMonitorColorsProvider),
        equals(RsMonitorCustomColors.defaults),
      );

      const customDarkBg = Color(0xFF041008);
      const customDarkInk = Color(0xFF00FF66);
      await notifier.setDarkBg(customDarkBg);
      await notifier.setDarkInk(customDarkInk);

      final darkPal = container.read(rsMonitorColorsProvider).toDarkPalette();
      expect(darkPal.bg, equals(customDarkBg));
      expect(darkPal.ink, equals(customDarkInk));
      expect(darkPal.inverseBg, equals(customDarkInk));
      expect(darkPal.inverseFg, equals(customDarkBg));
      expect(
          darkPal.line, equals(Color.lerp(customDarkBg, customDarkInk, 0.52)));
      expect(
          darkPal.muted, equals(Color.lerp(customDarkBg, customDarkInk, 0.78)));

      await notifier.applyInvertedFromDark();
      final lightPal = container.read(rsMonitorColorsProvider).toLightPalette();
      expect(lightPal.bg, equals(customDarkInk));
      expect(lightPal.ink, equals(customDarkBg));

      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('rs_monitor_custom_colors_v1');
      expect(saved, isNotNull);

      await notifier.resetDefaults();
      expect(
        container.read(rsMonitorColorsProvider),
        equals(RsMonitorCustomColors.defaults),
      );
    });

    test(
        'rsInstrumentsRightPanelProvider alterna y persiste gForces -> miniMap -> turnByTurn -> gForces',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(rsInstrumentsRightPanelProvider),
        equals(RsInstrumentsRightPanel.gForces),
      );
      await container.read(rsInstrumentsRightPanelProvider.notifier).toggle();
      expect(
        container.read(rsInstrumentsRightPanelProvider),
        equals(RsInstrumentsRightPanel.miniMap),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('rs_monitor_right_panel_v1'), equals('miniMap'));

      await container.read(rsInstrumentsRightPanelProvider.notifier).toggle();
      expect(
        container.read(rsInstrumentsRightPanelProvider),
        equals(RsInstrumentsRightPanel.turnByTurn),
      );
      expect(
        prefs.getString('rs_monitor_right_panel_v1'),
        equals('turnByTurn'),
      );

      await container.read(rsInstrumentsRightPanelProvider.notifier).toggle();
      expect(
        container.read(rsInstrumentsRightPanelProvider),
        equals(RsInstrumentsRightPanel.gForces),
      );
    });

    test(
        'FuelEfficiencySummary calcula rendimiento manual por km recorridos + litros desde la 1ra carga',
        () {
      final manual1 = FuelLogEntry(
        id: 'MAN-1',
        date: DateTime(2026, 12, 10),
        tripDistanceKm: 420.0,
        liters: 35.0,
        totalCostMxn: 875.0,
      );
      final restoredManual1 = FuelLogEntry.fromJson(manual1.toJson());
      expect(restoredManual1.tripDistanceKm, equals(420.0));
      expect(restoredManual1.directKmPerLiter, closeTo(12.0, 0.01));

      final summarySingle = FuelEfficiencySummary.fromLogs(
        <FuelLogEntry>[manual1],
        tankCapacityLiters: 50.0,
      );
      expect(summarySingle.lastKmPerLiter, closeTo(12.0, 0.01));
      expect(summarySingle.averageKmPerLiter, closeTo(12.0, 0.01));
      expect(summarySingle.bestKmPerLiter, closeTo(12.0, 0.01));
      expect(summarySingle.costPerKmMxn, closeTo(875.0 / 420.0, 0.01));
      expect(summarySingle.totalDistanceLoggedKm, equals(420.0));
      expect(summarySingle.estimatedFullTankRangeKm, closeTo(600.0, 0.1));
    });

    test(
        'DrivingEcoNotifier evalúa conducción suave, penaliza RPM/TPS altos, suma inercia y reinicia',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final eco = container.read(drivingEcoProvider.notifier);
      final t0 = DateTime(2026, 12, 14, 12, 0, 0);

      ObdTelemetryFrame frameAt(
        DateTime ts, {
        required double rpm,
        required int speedKmh,
        required double tps,
        required int gear,
        double engineLoad = 25.0,
      }) {
        return ObdTelemetryFrame(
          rpm: rpm,
          speedKmh: speedKmh,
          throttleTps: tps,
          engineLoad: engineLoad,
          timingAdvance: 14.0,
          intakeMapKpa: 45,
          coolantTempC: 88.0,
          intakeAirTempC: 26.0,
          batteryVolts: 14.1,
          estimatedGear: gear,
          vvtDephaserActive: false,
          kLineHz: 10,
          activeProtocol: 'ISO 14230-4 KWP',
          isSimulator: true,
          timestamp: ts,
        );
      }

      // 1. Conducción ecológica suave (marcha larga, TPS bajo, RPM <= 2200)
      for (var i = 0; i < 4; i++) {
        final ts = t0.add(Duration(seconds: i));
        eco.ingestTelemetrySample(
          frame: frameAt(ts, rpm: 2100, speedKmh: 60, tps: 16, gear: 4),
          obdActive: true,
          now: ts,
        );
      }
      final smooth = container.read(drivingEcoProvider);
      expect(smooth.hasSamples, isTrue);
      expect(smooth.isDrivingNow, isTrue);
      expect(smooth.isCoastingNow, isFalse);
      expect(smooth.overallScore, greaterThanOrEqualTo(90.0));
      expect(smooth.ecoLeaves, greaterThanOrEqualTo(4));
      expect(smooth.shiftAdvice, equals(EcoShiftAdvice.optimal));

      // 2. Aceleración brusca con RPM altas en 2ª
      for (var i = 4; i < 8; i++) {
        final ts = t0.add(Duration(seconds: i));
        eco.ingestTelemetrySample(
          frame: frameAt(
            ts,
            rpm: 4600,
            speedKmh: 55,
            tps: 78,
            gear: 2,
            engineLoad: 78.0,
          ),
          obdActive: true,
          now: ts,
        );
      }
      final aggressive = container.read(drivingEcoProvider);
      expect(aggressive.overallScore, lessThan(smooth.overallScore));
      expect(aggressive.shiftAdvice, equals(EcoShiftAdvice.shiftUp));
      expect(aggressive.isHeavyThrottleNow, isTrue);
      expect(aggressive.instantAccelerationScore, lessThan(55.0));

      // 3. Inercia / sin consumo DFCO con desaceleración suave real y mariposa cerrada
      final coastTs1 = t0.add(const Duration(seconds: 8));
      eco.ingestTelemetrySample(
        frame: frameAt(
          coastTs1,
          rpm: 2100,
          speedKmh: 54,
          tps: 2,
          gear: 5,
          engineLoad: 12.0,
        ),
        obdActive: true,
        now: coastTs1,
      );
      final coastTs2 = t0.add(const Duration(seconds: 9));
      eco.ingestTelemetrySample(
        frame: frameAt(
          coastTs2,
          rpm: 2020,
          speedKmh: 52,
          tps: 2,
          gear: 5,
          engineLoad: 12.0,
        ),
        obdActive: true,
        now: coastTs2,
      );
      final coasting = container.read(drivingEcoProvider);
      expect(coasting.isCoastingNow, isTrue);
      expect(coasting.shiftAdvice, equals(EcoShiftAdvice.coasting));
      expect(coasting.coastingDistanceKm, greaterThan(0.0));

      // 4. Reinicio de sesión Eco
      eco.resetEcoSession();
      final reset = container.read(drivingEcoProvider);
      expect(reset.hasSamples, isFalse);
      expect(reset.isDrivingNow, isFalse);
      expect(reset.isCoastingNow, isFalse);
      expect(reset.coastingDistanceKm, equals(0.0));
      expect(reset.overallScore, equals(100.0));
    });

    test(
        'DrivingEcoNotifier no marca inercia al acelerar (TPS rezagado o ECU sin PID 0111)',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final eco = container.read(drivingEcoProvider.notifier);
      final t0 = DateTime(2026, 12, 15, 10, 0, 0);

      ObdTelemetryFrame frameAt(
        DateTime ts, {
        required double rpm,
        required int speedKmh,
        required double tps,
        required int gear,
        required double load,
      }) {
        return ObdTelemetryFrame(
          rpm: rpm,
          speedKmh: speedKmh,
          throttleTps: tps,
          engineLoad: load,
          timingAdvance: 14.0,
          intakeMapKpa: 55,
          coolantTempC: 88.0,
          intakeAirTempC: 24.0,
          batteryVolts: 14.1,
          estimatedGear: gear,
          vvtDephaserActive: false,
          kLineHz: 10,
          activeProtocol: 'ISO 14230-4 KWP',
          isSimulator: false,
          timestamp: ts,
        );
      }

      // Caso A: acelerando aunque TPS llegue bajo o desfasado (0-3%)
      eco.ingestTelemetrySample(
        frame: frameAt(t0, rpm: 2100, speedKmh: 60, tps: 15, gear: 4, load: 30),
        obdActive: true,
        now: t0,
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 1)),
          rpm: 2500,
          speedKmh: 66,
          tps: 2,
          gear: 4,
          load: 65,
        ),
        obdActive: true,
        now: t0.add(const Duration(seconds: 1)),
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 2)),
          rpm: 2950,
          speedKmh: 73,
          tps: 2,
          gear: 4,
          load: 72,
        ),
        obdActive: true,
        now: t0.add(const Duration(seconds: 2)),
      );
      final staleTpsAccel = container.read(drivingEcoProvider);
      expect(staleTpsAccel.isCoastingNow, isFalse);
      expect(staleTpsAccel.coastingDistanceKm, equals(0.0));
      expect(staleTpsAccel.shiftAdvice, isNot(EcoShiftAdvice.coasting));

      // Caso B: ECU sin PID 0111 (tps = 0 siempre) acelerando con carga y RPM en subida
      eco.resetEcoSession();
      final t1 = DateTime(2026, 12, 15, 10, 5, 0);
      eco.ingestTelemetrySample(
        frame: frameAt(t1, rpm: 1900, speedKmh: 50, tps: 0, gear: 3, load: 45),
        obdActive: true,
        now: t1,
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t1.add(const Duration(seconds: 1)),
          rpm: 2450,
          speedKmh: 57,
          tps: 0,
          gear: 3,
          load: 74,
        ),
        obdActive: true,
        now: t1.add(const Duration(seconds: 1)),
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t1.add(const Duration(seconds: 2)),
          rpm: 2950,
          speedKmh: 65,
          tps: 0,
          gear: 3,
          load: 80,
        ),
        obdActive: true,
        now: t1.add(const Duration(seconds: 2)),
      );
      final noPid11Accel = container.read(drivingEcoProvider);
      expect(noPid11Accel.hasLiveTps, isFalse);
      expect(noPid11Accel.isCoastingNow, isFalse);
      expect(noPid11Accel.coastingDistanceKm, equals(0.0));
      expect(noPid11Accel.overallScore, lessThan(95.0));
    });

    test(
        'DrivingEcoNotifier penaliza frenado tardío sin IMU y no lo confunde con inercia',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final eco = container.read(drivingEcoProvider.notifier);
      final t0 = DateTime(2026, 12, 15, 10, 10, 0);
      const noImuState = GForceTelemetryState(
        usingHardwareSensor: false,
        isCalibrated: false,
      );

      ObdTelemetryFrame frameAt(
        DateTime ts, {
        required double rpm,
        required int speedKmh,
        required double tps,
        required int gear,
        required double load,
      }) {
        return ObdTelemetryFrame(
          rpm: rpm,
          speedKmh: speedKmh,
          throttleTps: tps,
          engineLoad: load,
          timingAdvance: 14.0,
          intakeMapKpa: 45,
          coolantTempC: 88.0,
          intakeAirTempC: 24.0,
          batteryVolts: 14.1,
          estimatedGear: gear,
          vvtDephaserActive: false,
          kLineHz: 10,
          activeProtocol: 'ISO 14230-4 KWP',
          isSimulator: false,
          timestamp: ts,
        );
      }

      // Acelerando primero
      for (var i = 0; i < 3; i++) {
        final ts = t0.add(Duration(seconds: i));
        eco.ingestTelemetrySample(
          frame: frameAt(
            ts,
            rpm: 2700 + i * 250.0,
            speedKmh: 62 + i * 6,
            tps: 40,
            gear: 4,
            load: 68,
          ),
          obdActive: true,
          gState: noImuState,
          now: ts,
        );
      }

      // Soltar acelerador y frenar fuerte y tarde (-12 km/h/s)
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 3)),
          rpm: 2400,
          speedKmh: 62,
          tps: 2,
          gear: 4,
          load: 15,
        ),
        obdActive: true,
        gState: noImuState,
        now: t0.add(const Duration(seconds: 3)),
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 4)),
          rpm: 1950,
          speedKmh: 50,
          tps: 2,
          gear: 4,
          load: 15,
        ),
        obdActive: true,
        gState: noImuState,
        now: t0.add(const Duration(seconds: 4)),
      );

      final lateBraking = container.read(drivingEcoProvider);
      expect(lateBraking.isCoastingNow, isFalse);
      expect(lateBraking.coastingDistanceKm, equals(0.0));
      expect(lateBraking.isHardBrakingNow, isTrue);
      expect(lateBraking.anticipationScore, lessThan(70.0));
      expect(lateBraking.currentTip, equals(EcoCoachTip.smoothBraking));
    });

    test(
        'DrivingEcoNotifier reduce el score claramente ante acelerones y frenadas tras 60s suaves',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final eco = container.read(drivingEcoProvider.notifier);
      final t0 = DateTime(2026, 12, 15, 10, 20, 0);

      ObdTelemetryFrame frameAt(
        DateTime ts, {
        required double rpm,
        required int speedKmh,
        required double tps,
        required int gear,
        required double load,
      }) {
        return ObdTelemetryFrame(
          rpm: rpm,
          speedKmh: speedKmh,
          throttleTps: tps,
          engineLoad: load,
          timingAdvance: 14.0,
          intakeMapKpa: 45,
          coolantTempC: 88.0,
          intakeAirTempC: 24.0,
          batteryVolts: 14.1,
          estimatedGear: gear,
          vvtDephaserActive: false,
          kLineHz: 10,
          activeProtocol: 'ISO 14230-4 KWP',
          isSimulator: false,
          timestamp: ts,
        );
      }

      // 60 segundos de conducción estable
      for (var i = 0; i < 60; i++) {
        final ts = t0.add(Duration(seconds: i));
        eco.ingestTelemetrySample(
          frame: frameAt(
            ts,
            rpm: 2050,
            speedKmh: 65,
            tps: 15,
            gear: 4,
            load: 24,
          ),
          obdActive: true,
          now: ts,
        );
      }
      expect(
          container.read(drivingEcoProvider).overallScore, greaterThan(92.0));

      // 5 segundos pisándole fuerte
      for (var i = 0; i < 5; i++) {
        final ts = t0.add(Duration(seconds: 60 + i));
        eco.ingestTelemetrySample(
          frame: frameAt(
            ts,
            rpm: 3800 + i * 250.0,
            speedKmh: 70 + i * 7,
            tps: 75,
            gear: 3,
            load: 82,
          ),
          obdActive: true,
          now: ts,
        );
      }

      // 3 segundos frenando tarde
      for (var i = 0; i < 3; i++) {
        final ts = t0.add(Duration(seconds: 65 + i));
        eco.ingestTelemetrySample(
          frame: frameAt(
            ts,
            rpm: 3200 - i * 450.0,
            speedKmh: 84 - i * 14,
            tps: 2,
            gear: 4,
            load: 14,
          ),
          obdActive: true,
          now: ts,
        );
      }

      final afterSpiritedBurst = container.read(drivingEcoProvider);
      expect(afterSpiritedBurst.overallScore, lessThan(85.0));
    });

    test(
        'DrivingEcoNotifier calibra el piso TPS en ralentí (~11% Sirius 34) sin falsas inercias',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final eco = container.read(drivingEcoProvider.notifier);
      final t0 = DateTime(2026, 12, 15, 10, 30, 0);

      ObdTelemetryFrame frameAt(
        DateTime ts, {
        required double rpm,
        required int speedKmh,
        required double tps,
        required int gear,
        required double load,
      }) {
        return ObdTelemetryFrame(
          rpm: rpm,
          speedKmh: speedKmh,
          throttleTps: tps,
          engineLoad: load,
          timingAdvance: 14.0,
          intakeMapKpa: 45,
          coolantTempC: 88.0,
          intakeAirTempC: 24.0,
          batteryVolts: 14.1,
          estimatedGear: gear,
          vvtDephaserActive: false,
          kLineHz: 10,
          activeProtocol: 'ISO 14230-4 KWP',
          isSimulator: false,
          timestamp: ts,
        );
      }

      // Ralentí detenido con piso TPS OEM ~11%
      eco.ingestTelemetrySample(
        frame: frameAt(t0, rpm: 820, speedKmh: 0, tps: 11.0, gear: 0, load: 20),
        obdActive: true,
        now: t0,
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 1)),
          rpm: 820,
          speedKmh: 0,
          tps: 11.0,
          gear: 0,
          load: 20,
        ),
        obdActive: true,
        now: t0.add(const Duration(seconds: 1)),
      );

      // En marcha acelerando suavemente con TPS=16%: NO debe marcar inercia
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 2)),
          rpm: 2050,
          speedKmh: 60,
          tps: 16.0,
          gear: 4,
          load: 35,
        ),
        obdActive: true,
        now: t0.add(const Duration(seconds: 2)),
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 3)),
          rpm: 2150,
          speedKmh: 62,
          tps: 16.0,
          gear: 4,
          load: 36,
        ),
        obdActive: true,
        now: t0.add(const Duration(seconds: 3)),
      );
      final accelerating = container.read(drivingEcoProvider);
      expect(accelerating.isCoastingNow, isFalse);
      expect(accelerating.coastingDistanceKm, equals(0.0));

      // Al soltar gas en 4ª (TPS=11.5% cerca del piso de ralentí y desaceleración suave)
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 4)),
          rpm: 2100,
          speedKmh: 60,
          tps: 11.5,
          gear: 4,
          load: 12,
        ),
        obdActive: true,
        now: t0.add(const Duration(seconds: 4)),
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(seconds: 5)),
          rpm: 2040,
          speedKmh: 58,
          tps: 11.5,
          gear: 4,
          load: 12,
        ),
        obdActive: true,
        now: t0.add(const Duration(seconds: 5)),
      );
      final coastingSirius = container.read(drivingEcoProvider);
      expect(coastingSirius.isCoastingNow, isTrue);
      expect(coastingSirius.shiftAdvice, equals(EcoShiftAdvice.coasting));
      expect(coastingSirius.coastingDistanceKm, greaterThan(0.0));
    });

    test(
        'RsMonitorSyncedPresetNotifier persiste Mi Preset, aplica 4 colores RGB y valida presets v2.9',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final presetLabels = rsMonitorColorPresets.map((p) => p.label).toList();
      expect(
          presetLabels, equals(['NARANJA OEM', 'ÁMBAR VDO', 'BLANCO / NEGRO']));
      expect(presetLabels, isNot(contains('VERDE R.S.')));
      expect(presetLabels, isNot(contains('ROJO TROPHY')));
      expect(presetLabels, isNot(contains('AZUL CUP')));
      expect(
          rsMonitorColorPresets.first.darkBg, equals(const Color(0xFF000000)));
      expect(
        rsMonitorColorPresets.first.darkInk,
        equals(const Color(0xFFFF411A)),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      const customColors = RsMonitorCustomColors(
        darkBg: Color(0xFF000000),
        darkInk: Color(0xFFFF411A),
        lightBg: Color(0xFFFF411A),
        lightInk: Color(0xFF000000),
      );
      await container
          .read(rsMonitorSyncedPresetProvider.notifier)
          .savePreset(customColors, timestampMs: 2000);

      final syncedState = container.read(rsMonitorSyncedPresetProvider);
      expect(syncedState.preset, isNotNull);
      expect(syncedState.preset!.colors, equals(customColors));
      expect(syncedState.preset!.updatedAtMs, equals(2000));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('rs_monitor_custom_preset_v1'), isNotNull);

      const olderRemote = RsMonitorSyncedPreset(
        colors: RsMonitorCustomColors.defaults,
        updatedAtMs: 1000,
        syncedToCloud: true,
      );
      final newerRemote = RsMonitorSyncedPreset(
        colors: customColors.copyWith(darkInk: const Color(0xFFFFB000)),
        updatedAtMs: 3000,
        syncedToCloud: true,
      );
      expect(
        RsMonitorSyncedPresetNotifier.mergeByTimestamp(
          syncedState.preset,
          olderRemote,
        ),
        equals(syncedState.preset),
      );
      expect(
        RsMonitorSyncedPresetNotifier.mergeByTimestamp(
          syncedState.preset,
          newerRemote,
        ),
        equals(newerRemote),
      );

      await container
          .read(rsMonitorColorsProvider.notifier)
          .applyColors(customColors);
      expect(container.read(rsMonitorColorsProvider), equals(customColors));
    });

    test(
        'TactileClickBinaryMessenger intercepta SystemSound.click y reenvía otros mensajes',
        () async {
      final delegate = _RecordingBinaryMessenger();
      final messenger = TactileClickBinaryMessenger(delegate);
      var clickCount = 0;

      TactileSoundHook.setTestHarness(
        active: true,
        onClick: () => clickCount++,
      );
      addTearDown(TactileSoundHook.clearTestHarness);

      const codec = JSONMethodCodec();
      final clickPayload = codec.encodeMethodCall(
        MethodCall('SystemSound.play', SystemSoundType.click.toString()),
      );
      await messenger.send(SystemChannels.platform.name, clickPayload);
      expect(clickCount, equals(1));
      expect(delegate.forwarded, isEmpty);

      final hapticPayload = codec.encodeMethodCall(
        const MethodCall(
            'HapticFeedback.vibrate', 'HapticFeedbackType.lightImpact'),
      );
      await messenger.send(SystemChannels.platform.name, hapticPayload);
      expect(clickCount, equals(1));
      expect(delegate.forwarded.length, equals(1));

      final otherPayload = codec.encodeMethodCall(const MethodCall('ping'));
      await messenger.send('custom/channel', otherPayload);
      expect(clickCount, equals(1));
      expect(delegate.forwarded.length, equals(2));
    });

    test(
        'ObdConnectionModeNotifier omite disconnect redundante en estado disconnected y maneja RFCOMM_CONNECT_ERR',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_obd_auto_connect': false,
        'rs_ecu_bt_enabled': true,
      });

      const rfcommChannel = MethodChannel('com.renaultsport.clio172/rfcomm');
      final rfcommCalls = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(rfcommChannel,
          (MethodCall call) async {
        rfcommCalls.add(call.method);
        if (call.method == 'getPairedDevices') {
          return <dynamic>[];
        }
        if (call.method == 'connect') {
          throw PlatformException(
            code: 'RFCOMM_CONNECT_ERR',
            message: 'insecure_spp: read failed',
          );
        }
        if (call.method == 'disconnect') {
          return true;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(rfcommChannel, null),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(obdConnectionModeProvider.notifier);
      await notifier.connectToBluetoothAdapter(
        macAddress: '00:1D:A5:0B:10:F2',
        deviceName: 'OBDII',
      );

      final socketCalls =
          rfcommCalls.where((m) => m != 'getPairedDevices').toList();
      expect(socketCalls, equals(<String>['connect', 'disconnect']));
      expect(
        container.read(obdConnectionModeProvider).linkStatus,
        equals(ObdLinkStatus.reconnecting),
      );
      expect(
        notifier.activeDataSource.currentLogs.any(
          (line) => line.contains('RFCOMM_CONNECT_ERR'),
        ),
        isTrue,
      );

      await notifier.cancelConnecting();
    });

    test('UsbObdDevice parsea mapa nativo FTDI y detecta adaptador OBD2', () {
      final dev = UsbObdDevice.fromChannelMap(<String, dynamic>{
        'deviceId': 1002,
        'deviceName': '/dev/bus/usb/001/002',
        'productName': 'vLinker FS USB',
        'manufacturerName': 'FTDI',
        'vendorId': 0x0403,
        'productId': 0x6015,
        'driverName': 'FTDI',
        'hasPermission': true,
      });

      expect(dev.deviceId, equals(1002));
      expect(dev.displayName, equals('vLinker FS USB'));
      expect(dev.vidPidHex, equals('0403:6015'));
      expect(dev.looksLikeObdAdapter, isTrue);
      expect(dev.hasPermission, isTrue);
    });

    test(
        'ObdConnectionModeNotifier soporta transporte USB, baud rate, handshake FTDI y USB_PERM_DENIED',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_obd_auto_connect': false,
        'rs_ecu_bt_enabled': true,
      });

      const rfcommChannel = MethodChannel('com.renaultsport.clio172/rfcomm');
      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      var denyUsbPerm = false;
      messenger.setMockMethodCallHandler(rfcommChannel,
          (MethodCall call) async {
        if (call.method == 'getPairedDevices') return <dynamic>[];
        if (call.method == 'disconnect') return true;
        return null;
      });
      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'listDevices') {
          return <dynamic>[
            <String, dynamic>{
              'deviceId': 1002,
              'deviceName': '/dev/bus/usb/001/002',
              'productName': 'vLinker FS USB',
              'manufacturerName': 'FTDI',
              'vendorId': 0x0403,
              'productId': 0x6015,
              'driverName': 'FTDI',
              'hasPermission': !denyUsbPerm,
            },
          ];
        }
        if (call.method == 'connect') {
          if (denyUsbPerm) {
            throw PlatformException(
              code: 'USB_PERM_DENIED',
              message: 'Permiso USB Host denegado',
            );
          }
          return <String, dynamic>{
            'connected': true,
            'deviceId': 1002,
            'deviceName': '/dev/bus/usb/001/002',
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'sendCommand') {
          final args = call.arguments as Map<dynamic, dynamic>?;
          final cmd =
              ((args?['command'] as String?) ?? '').trim().toUpperCase();
          if (cmd == 'ATZ') return 'ELM327 v2.2';
          if (cmd == 'ATRV') return '12.6V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (cmd == '010C' || cmd == '010C1') return '41 0C 0D AC';
          if (cmd == '0105' || cmd == '01051') return '41 05 7A';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(rfcommChannel, null);
        messenger.setMockMethodCallHandler(usbChannel, null);
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(obdConnectionModeProvider.notifier);
      final prefs = await SharedPreferences.getInstance();

      await notifier.setPreferredUsbBaudRate(38400);
      expect(prefs.getInt('rs_obd_usb_baud'), equals(38400));
      expect(
        container.read(obdConnectionModeProvider).preferredUsbBaudRate,
        equals(38400),
      );

      await notifier.setPreferredUsbBaudRate(null);
      expect(prefs.containsKey('rs_obd_usb_baud'), isFalse);
      expect(
        container.read(obdConnectionModeProvider).preferredUsbBaudRate,
        isNull,
      );

      await notifier.setTransportType(ObdTransportType.usb);
      var state = container.read(obdConnectionModeProvider);
      expect(state.transportType, equals(ObdTransportType.usb));
      expect(state.mode, equals(ObdConnectionMode.realElm327Usb));
      expect(prefs.getString('rs_obd_transport_type'), equals('usb'));
      expect(state.usbDevices.length, equals(1));
      expect(state.usbDevices.first.driverName, equals('FTDI'));

      await notifier.connectToUsbAdapter(
        deviceId: 1002,
        deviceName: 'vLinker FS USB',
      );
      state = container.read(obdConnectionModeProvider);
      expect(state.linkStatus, equals(ObdLinkStatus.connectedEcuReady));
      expect(state.isConnected, isTrue);
      expect(state.activeUsbBaudRate, equals(115200));
      expect(notifier.activeDataSource.sourceName, contains('FTDI'));

      await notifier.setEcuEnabled(false);

      denyUsbPerm = true;
      await notifier.connectToUsbAdapter(
        deviceId: 1002,
        deviceName: 'vLinker FS USB',
      );
      state = container.read(obdConnectionModeProvider);
      expect(state.linkStatus, equals(ObdLinkStatus.disconnected));
      expect(state.isConnected, isFalse);
      expect(state.activeUsbBaudRate, isNull);

      await notifier.setTransportType(ObdTransportType.bluetooth);
      state = container.read(obdConnectionModeProvider);
      expect(state.transportType, equals(ObdTransportType.bluetooth));
      expect(state.mode, equals(ObdConnectionMode.realElm327Bluetooth));
      expect(prefs.getString('rs_obd_transport_type'), equals('bluetooth'));
    });

    test(
        'RenaultKwpRegistry decodifica identidad 2180, bloques 21xx, rechaza 7F21 y valida contra OBD Mode 01',
        () {
      final identity = RenaultEcuIdentity.parse(
        '61 80 82 00 16 15 42 02 13 82 00 05 68 12 01 00 45 00',
      );
      expect(identity, isNotNull);
      expect(identity!.partNumber, equals('8200161542'));
      expect(identity.supplierCode, equals('213'));
      expect(identity.supplierName, equals('Siemens'));
      expect(identity.hardwareNumber, equals('8200056812'));
      expect(identity.softwareVersion, equals('0100'));
      expect(identity.calibrationVersion, equals('4500'));

      final profile = RenaultKwpRegistry.builtInProfiles.firstWhere(
        (p) => p.id == 'sirius34_21a0',
      );
      expect(profile.parseResponse('7F 21 12'), isNull);
      expect(profile.parseResponse('NO DATA'), isNull);

      // 6000 RPM (5DC0), 90°C (82), IAT 25°C (41), 116 km/h (74), TPS 100% (FF),
      // MAP 100 kPa (64), 14.1V (8D), Advance +18° (A4), pad 00 00 00
      final sample = profile.parseResponse(
        '61 A0 5D C0 82 41 74 FF 64 8D A4 00 00 00',
      );
      expect(sample, isNotNull);
      final frame = sample!.applyToFrame(
        ObdTelemetryFrame.initial(isSimulator: false),
        kLineHz: 24,
      );
      expect(frame.rpm, closeTo(6000.0, 0.1));
      expect(frame.coolantTempC, closeTo(90.0, 0.1));
      expect(frame.intakeAirTempC, closeTo(25.0, 0.1));
      expect(frame.speedKmh, equals(116));
      expect(frame.throttleTps, closeTo(100.0, 0.2));
      expect(frame.intakeMapKpa, equals(100));
      expect(frame.batteryVolts, closeTo(14.1, 0.05));
      expect(frame.timingAdvance, closeTo(18.0, 0.1));
      expect(frame.estimatedGear, equals(3));
      expect(frame.vvtDephaserActive, isTrue);
      expect(frame.kLineHz, equals(24));

      expect(
        RenaultKwpRegistry.matchesObdGroundTruth(
          sample,
          obdRpm: 6040.0,
          obdCoolantC: 91.0,
        ),
        isTrue,
      );
      expect(
        RenaultKwpRegistry.matchesObdGroundTruth(
          sample,
          obdRpm: 900.0,
          obdCoolantC: 90.0,
        ),
        isFalse,
      );
      expect(RenaultKwpRegistry.matchesObdGroundTruth(sample), isFalse);

      final roundTrip = RenaultKwpRegistry.parseCustomProfileJson(
        jsonEncode(profile.toJson()),
      );
      expect(roundTrip, isNotNull);
      expect(roundTrip!.id, equals(profile.id));
      expect(roundTrip.fields.length, equals(profile.fields.length));
    });

    test(
        'RealElm327BluetoothDataSource aplica STN Turbo USB (STI, STSBR 500k post-ATZ y STPTRQ P3 con fallback a 56ms)',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      final events = <String>[];
      var failLowP3 = false;
      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'connect') {
          events.add('connect');
          return <String, dynamic>{
            'connected': true,
            'deviceId': 1002,
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'upgradeStnBaudRate') {
          events.add('upgradeStnBaudRate');
          return <String, dynamic>{
            'upgraded': true,
            'baudRate': 500000,
          };
        }
        if (call.method == 'sendCommand') {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final cmd = (((call.arguments as Map<dynamic, dynamic>?)?['command']
                      as String?) ??
                  '')
              .trim()
              .toUpperCase();
          events.add('cmd:$cmd');
          if (cmd == 'ATZ') return 'ELM327 v2.2';
          if (cmd == 'STI') return 'vLinker FS v2.2.58 (STN2120)';
          if (cmd == 'ATRV') return '14.1V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (cmd.startsWith('STPTRQ')) {
            if (failLowP3 && (cmd == 'STPTRQ 20' || cmd == 'STPTRQ 12')) {
              return '?';
            }
            return 'OK';
          }
          if (cmd == '010C' || cmd == '010C1') return '41 0C 0D AC';
          if (cmd == '0105' || cmd == '01051') return '41 05 82';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(usbChannel, null));

      final ds = RealElm327BluetoothDataSource();
      ds.setUsbTurboEnabled(true);
      await ds.connectUsb(deviceId: 1002, deviceLabel: 'vLinker FS USB');

      expect(ds.isStnAdapter, isTrue);
      expect(ds.activeUsbBaudRate, equals(500000));
      expect(ds.activeStnP3Ms, equals(12));
      expect(events.contains('cmd:STWBR'), isFalse);
      expect(
        events.indexOf('upgradeStnBaudRate'),
        greaterThan(events.indexOf('cmd:ATAT1')),
      );
      await ds.disconnect();

      events.clear();
      failLowP3 = true;
      await ds.connectUsb(deviceId: 1002, deviceLabel: 'vLinker FS USB');
      expect(ds.activeStnP3Ms, equals(56));
      expect(events, contains('cmd:STPTRQ 56'));
      await ds.disconnect();
    });

    test(
        'scanRenaultNativeBlocks detecta bloques 21xx bajo header fisico, restaura ATSH 8110F1 y persiste switches Turbo/Renault',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_obd_auto_connect': false,
        'rs_ecu_bt_enabled': true,
      });

      const rfcommChannel = MethodChannel('com.renaultsport.clio172/rfcomm');
      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      var activeHeader = '8110F1';
      final sentCommands = <String>[];
      messenger.setMockMethodCallHandler(rfcommChannel,
          (MethodCall call) async {
        if (call.method == 'getPairedDevices') return <dynamic>[];
        if (call.method == 'disconnect') return true;
        return null;
      });
      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'listDevices') {
          return <dynamic>[
            <String, dynamic>{
              'deviceId': 1002,
              'deviceName': '/dev/bus/usb/001/002',
              'productName': 'vLinker FS USB',
              'vendorId': 0x0403,
              'productId': 0x6015,
              'driverName': 'FTDI',
              'hasPermission': true,
            },
          ];
        }
        if (call.method == 'connect') {
          return <String, dynamic>{
            'connected': true,
            'deviceId': 1002,
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'upgradeStnBaudRate') {
          return <String, dynamic>{'upgraded': true, 'baudRate': 500000};
        }
        if (call.method == 'sendCommand') {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final cmd = (((call.arguments as Map<dynamic, dynamic>?)?['command']
                      as String?) ??
                  '')
              .trim()
              .toUpperCase();
          sentCommands.add(cmd);
          if (cmd.startsWith('ATSH ')) {
            activeHeader = cmd.substring(5).replaceAll(' ', '');
            return 'OK';
          }
          if (cmd == 'ATZ') return 'ELM327 v2.2';
          if (cmd == 'STI') return 'vLinker FS (STN2120)';
          if (cmd == 'ATRV') return '14.0V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (cmd == '010C' || cmd == '010C1') return '41 0C 0D AC'; // 875 RPM
          if (cmd == '0105' || cmd == '01051') return '41 05 82'; // 90 °C
          if (cmd.startsWith('21') && activeHeader != '817AF1') {
            return '7F 21 11';
          }
          if (cmd == '10C0') return '50 C0';
          if (cmd == '2180') {
            return '61 80 82 00 16 15 42 02 13 82 00 05 68 12 01 00 45 00';
          }
          if (cmd == '21A0') {
            return '61 A0 0D AC 82 41 00 14 2D 8C 80 00 00 00';
          }
          if (cmd.startsWith('21')) return '7F 21 12';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(rfcommChannel, null);
        messenger.setMockMethodCallHandler(usbChannel, null);
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(obdConnectionModeProvider.notifier);
      final prefs = await SharedPreferences.getInstance();

      await notifier.setUsbTurboModeEnabled(false);
      expect(prefs.getBool('rs_obd_usb_turbo'), isFalse);
      await notifier.setUsbTurboModeEnabled(true);
      expect(prefs.getBool('rs_obd_usb_turbo'), isTrue);

      await notifier.setRenaultNativeBlocksEnabled(true);
      expect(prefs.getBool('rs_obd_renault_native_blocks'), isTrue);
      expect(
        container.read(obdConnectionModeProvider).renaultNativeBlocksEnabled,
        isTrue,
      );

      await notifier.connectToUsbAdapter(
        deviceId: 1002,
        deviceName: 'vLinker FS USB',
      );
      final scan = await notifier.scanRenaultNativeBlocks();
      expect(scan, isNotNull);
      expect(scan!.usedPhysicalHeader, isTrue);
      expect(scan.ecuIdentity?.supplierName, equals('Siemens'));
      expect(scan.discoveredBlocks.length, equals(2));
      expect(scan.matchedProfileId, equals('sirius34_21a0'));
      expect(activeHeader, equals('8110F1'));
      expect(sentCommands, contains('ATSH 817AF1'));
      expect(sentCommands, contains('ATSH 8110F1'));
    });

    test(
        'Jc5GearTracker evita falsos saltos a 3ra/4ta/5ta al pisar embrague y confirma reduccion a 1ra',
        () {
      final tracker = Jc5GearTracker();
      final t0 = DateTime(2026, 12, 19, 10, 0, 0);

      // En 2ª estabilizada (40 km/h @ 2920 RPM)
      expect(tracker.update(rpm: 2920, speedKmh: 40, now: t0), equals(0));
      expect(
        tracker.update(
          rpm: 2920,
          speedKmh: 40,
          now: t0.add(const Duration(milliseconds: 450)),
        ),
        equals(2),
      );

      // Pisar embrague: RPM cae rápido manteniendo velocidad
      final seenDuringClutch = <int>[
        tracker.update(
          rpm: 2050,
          speedKmh: 40,
          now: t0.add(const Duration(milliseconds: 650)),
        ),
        tracker.update(
          rpm: 1500,
          speedKmh: 38,
          now: t0.add(const Duration(milliseconds: 850)),
        ),
        tracker.update(
          rpm: 900,
          speedKmh: 36,
          now: t0.add(const Duration(milliseconds: 1050)),
        ),
      ];
      expect(seenDuringClutch.any((g) => g >= 3), isFalse);
      expect(seenDuringClutch.last, equals(0));
      expect(tracker.isClutchDisengaged, isTrue);

      // Engranar 1ª estabilizada (18 km/h @ 2170 RPM): la 1ra muestra absorbe el salto de RPM,
      // y dos muestras estables separadas >=380ms confirman 1ª.
      tracker.update(
        rpm: 2170,
        speedKmh: 18,
        now: t0.add(const Duration(milliseconds: 1500)),
      );
      expect(
        tracker.update(
          rpm: 2170,
          speedKmh: 18,
          now: t0.add(const Duration(milliseconds: 2000)),
        ),
        equals(0),
      );
      expect(
        tracker.update(
          rpm: 2170,
          speedKmh: 18,
          now: t0.add(const Duration(milliseconds: 2450)),
        ),
        equals(1),
      );
      expect(tracker.isClutchDisengaged, isFalse);
    });

    test(
        'DrivingEcoNotifier solicita upshift en crucero constante y bloquea coasting/upshift con embrague',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final eco = container.read(drivingEcoProvider.notifier);
      final t0 = DateTime(2026, 12, 19, 11, 0, 0);

      ObdTelemetryFrame frameAt(
        DateTime ts, {
        required double rpm,
        required int speedKmh,
        required double tps,
        required int gear,
        double load = 35.0,
      }) {
        return ObdTelemetryFrame(
          rpm: rpm,
          speedKmh: speedKmh,
          throttleTps: tps,
          engineLoad: load,
          timingAdvance: 14.0,
          intakeMapKpa: 45,
          coolantTempC: 88.0,
          intakeAirTempC: 24.0,
          batteryVolts: 14.1,
          estimatedGear: gear,
          vvtDephaserActive: false,
          kLineHz: 10,
          activeProtocol: 'ISO 14230-4 KWP',
          isSimulator: false,
          timestamp: ts,
        );
      }

      // 2ª constante a 2350 RPM (por debajo de 2500 RPM): tras >=2s pide subir marcha
      for (var i = 0; i < 4; i++) {
        final ts = t0.add(Duration(seconds: i));
        eco.ingestTelemetrySample(
          frame: frameAt(ts, rpm: 2350, speedKmh: 32, tps: 15, gear: 2),
          obdActive: true,
          now: ts,
        );
      }
      expect(
        container.read(drivingEcoProvider).shiftAdvice,
        equals(EcoShiftAdvice.shiftUp),
      );

      // Caída rápida de RPM (embrague): no debe marcar inercia ni upshift
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(milliseconds: 3500)),
          rpm: 1700,
          speedKmh: 32,
          tps: 2,
          gear: 0,
          load: 12.0,
        ),
        obdActive: true,
        now: t0.add(const Duration(milliseconds: 3500)),
      );
      eco.ingestTelemetrySample(
        frame: frameAt(
          t0.add(const Duration(milliseconds: 4000)),
          rpm: 1100,
          speedKmh: 31,
          tps: 2,
          gear: 0,
          load: 12.0,
        ),
        obdActive: true,
        now: t0.add(const Duration(milliseconds: 4000)),
      );
      final afterClutch = container.read(drivingEcoProvider);
      expect(afterClutch.isCoastingNow, isFalse);
      expect(afterClutch.shiftAdvice, equals(EcoShiftAdvice.idle));
    });

    test(
        'TripSessionNotifier reinicia sesión y Driving Eco tras suspensión >=15min o motor apagado >=10min',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final trip = container.read(tripSessionProvider.notifier);
      final eco = container.read(drivingEcoProvider.notifier);
      final t0 = DateTime(2026, 12, 19, 12, 0, 0);

      ObdTelemetryFrame makeFrame(DateTime ts) => ObdTelemetryFrame(
            rpm: 2400,
            speedKmh: 45,
            throttleTps: 18,
            engineLoad: 30,
            timingAdvance: 14,
            intakeMapKpa: 45,
            coolantTempC: 88,
            intakeAirTempC: 24,
            batteryVolts: 14.1,
            estimatedGear: 3,
            vvtDephaserActive: false,
            kLineHz: 10,
            activeProtocol: 'ISO 14230-4 KWP',
            isSimulator: false,
            timestamp: ts,
          );

      trip.ingestVehicleSample(makeFrame(t0), now: t0);
      eco.ingestTelemetrySample(frame: makeFrame(t0), obdActive: true, now: t0);
      eco.ingestTelemetrySample(
        frame: makeFrame(t0.add(const Duration(seconds: 2))),
        obdActive: true,
        now: t0.add(const Duration(seconds: 2)),
      );
      expect(container.read(tripSessionProvider).vehicleStats, isNotEmpty);
      expect(container.read(drivingEcoProvider).hasSamples, isTrue);

      trip.onAppPaused(now: t0.add(const Duration(seconds: 10)));
      final resumeAt = t0.add(const Duration(minutes: 21));
      trip.onAppResumed(now: resumeAt);
      expect(container.read(tripSessionProvider).vehicleStats, isEmpty);
      expect(container.read(tripSessionProvider).startedAt, equals(resumeAt));
      expect(container.read(drivingEcoProvider).hasSamples, isFalse);

      // Reinicio por corte de contacto prolongado (>=10 min)
      final t1 = resumeAt.add(const Duration(minutes: 1));
      trip.onObdLinkStatusChanged(ObdLinkStatus.connectedEcuReady, now: t1);
      trip.ingestVehicleSample(makeFrame(t1), now: t1);
      trip.onObdLinkStatusChanged(
        ObdLinkStatus.adapterConnectedEcuWaiting,
        now: t1.add(const Duration(minutes: 1)),
      );
      final reconnectAt = t1.add(const Duration(minutes: 12));
      trip.onObdLinkStatusChanged(
        ObdLinkStatus.connectedEcuReady,
        now: reconnectAt,
      );
      expect(container.read(tripSessionProvider).vehicleStats, isEmpty);
      expect(
        container.read(tripSessionProvider).startedAt,
        equals(reconnectAt),
      );
    });

    test(
        'RealElm327BluetoothDataSource sondea PIDs extra prioritarios (010B MAP y 010E avance) en rsMonitorFast',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      final polled = <String>[];
      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'connect') {
          return <String, dynamic>{
            'connected': true,
            'deviceId': 1002,
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'sendCommand') {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final cmd = (((call.arguments as Map<dynamic, dynamic>?)?['command']
                      as String?) ??
                  '')
              .trim()
              .toUpperCase();
          polled.add(cmd);
          if (cmd == 'ATZ') return 'ELM327 v2.2';
          if (cmd == 'STI') return '?';
          if (cmd == 'ATRV') return '14.0V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (cmd == '010C' || cmd == '010C1') return '41 0C 0D AC';
          if (cmd == '0105' || cmd == '01051') return '41 05 82';
          if (cmd == '010B' || cmd == '010B1') return '41 0B 48'; // 72 kPa
          if (cmd == '010E' || cmd == '010E1') return '41 0E A0'; // 16.0 deg
          if (cmd == '010D' || cmd == '010D1') return '41 0D 28'; // 40 km/h
          if (cmd == '0111' || cmd == '01111') return '41 11 33';
          if (cmd == '0104' || cmd == '01041') return '41 04 40';
          if (cmd == '010F' || cmd == '010F1') return '41 0F 41';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(usbChannel, null));

      final ds = RealElm327BluetoothDataSource();
      ds.setPollingProfile(
        ObdPollingProfile.rsMonitorFast,
        includeExtendedPids: true,
        extraPriorityPids: const <String>{'010B', '010E'},
      );
      await ds.connectUsb(deviceId: 1002, deviceLabel: 'vLinker FS USB');
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(ds.currentFrame.intakeMapKpa, equals(72));
      expect(ds.currentFrame.timingAdvance, closeTo(16.0, 0.1));
      expect(polled.any((c) => c.startsWith('010B')), isTrue);
      expect(polled.any((c) => c.startsWith('010E')), isTrue);
      await ds.disconnect();
    });

    test(
        'AppSettingsState serializa velocidad global, GALA, gestos y visualizador de forma retrocompatible',
        () {
      final legacy = AppSettingsState.fromJson(<String, dynamic>{
        'performanceMode': true,
      });
      expect(legacy.speedSourceMode, equals(SpeedSourceMode.obd));
      expect(legacy.speedAutoVolume.enabled, isFalse);
      expect(
        legacy.speedAutoVolume.sensitivity,
        equals(SpeedVolumeSensitivity.medium),
      );
      expect(legacy.speedAutoVolume.activationSpeedKmh, equals(40));
      expect(legacy.multimediaGesturesEnabled, isTrue);
      expect(legacy.multimediaVisualizerEnabled, isTrue);

      final custom = legacy.copyWith(
        speedSourceMode: SpeedSourceMode.gps,
        speedAutoVolume: const SpeedAutoVolumeSettings(
          enabled: true,
          sensitivity: SpeedVolumeSensitivity.high,
          activationSpeedKmh: 95,
        ).normalized(),
        multimediaGesturesEnabled: false,
        multimediaVisualizerEnabled: false,
      );
      final roundTrip = AppSettingsState.fromJson(custom.toJson());
      expect(roundTrip.speedSourceMode, equals(SpeedSourceMode.gps));
      expect(roundTrip.speedAutoVolume.enabled, isTrue);
      expect(
        roundTrip.speedAutoVolume.sensitivity,
        equals(SpeedVolumeSensitivity.high),
      );
      expect(roundTrip.speedAutoVolume.activationSpeedKmh, equals(80));
      expect(roundTrip.multimediaGesturesEnabled, isFalse);
      expect(roundTrip.multimediaVisualizerEnabled, isFalse);
    });

    test(
        'resolveVehicleSpeed y proveedores propagan SpeedSourceMode.gps vs SpeedSourceMode.obd globalmente',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final t0 = DateTime(2026, 12, 19, 14, 0, 0);
      final obdFrame = ObdTelemetryFrame(
        rpm: 2920,
        speedKmh: 95,
        throttleTps: 18,
        engineLoad: 30,
        timingAdvance: 14,
        intakeMapKpa: 45,
        coolantTempC: 88,
        intakeAirTempC: 24,
        batteryVolts: 14.1,
        estimatedGear: 5,
        vvtDephaserActive: false,
        kLineHz: 10,
        activeProtocol: 'ISO 14230-4 KWP',
        isSimulator: false,
        timestamp: t0,
      );

      final resolvedGps = resolveVehicleSpeed(
        sourceMode: SpeedSourceMode.gps,
        frame: obdFrame,
        obdActive: true,
        gpsSpeedKmh: 40.0,
      );
      expect(resolvedGps.isGps, isTrue);
      expect(resolvedGps.isObd, isFalse);
      expect(resolvedGps.speedKmh, closeTo(40.0, 0.01));

      final resolvedGpsNoFix = resolveVehicleSpeed(
        sourceMode: SpeedSourceMode.gps,
        frame: obdFrame,
        obdActive: true,
        gpsSpeedKmh: null,
      );
      expect(resolvedGpsNoFix.hasSignal, isFalse);

      final resolvedObd = resolveVehicleSpeed(
        sourceMode: SpeedSourceMode.obd,
        frame: obdFrame,
        obdActive: true,
        gpsSpeedKmh: 40.0,
      );
      expect(resolvedObd.isObd, isTrue);
      expect(resolvedObd.speedKmh, closeTo(95.0, 0.01));

      const trackGps = TrackMapTelemetryState(
        currentGpsPosition: LatLng(20.6597, -103.3496),
        hasRealGpsFix: true,
        currentSpeedMps: 40.0 / 3.6,
      );
      const l10n = AppL10n(Locale('es'));
      final evalSpeedGps = RsMetricCatalog.evaluate(
        metric: RsMetricId.speedKmh,
        frame: obdFrame,
        obdActive: true,
        speedSourceMode: SpeedSourceMode.gps,
        gState: const GForceTelemetryState(),
        sprint: const ZeroToHundredSprintState(),
        trip: TripSessionState.initial(now: t0),
        track: trackGps,
        l10n: l10n,
      );
      expect(evalSpeedGps.valueText, equals('40'));
      expect(evalSpeedGps.sourceLabel, equals('GPS'));

      final evalGearGps = RsMetricCatalog.evaluate(
        metric: RsMetricId.gear,
        frame: obdFrame,
        obdActive: true,
        speedSourceMode: SpeedSourceMode.gps,
        gState: const GForceTelemetryState(),
        sprint: const ZeroToHundredSprintState(),
        trip: TripSessionState.initial(now: t0),
        track: trackGps,
        l10n: l10n,
      );
      // 40 km/h @ 2920 RPM corresponde a 2da en JC5-129, ignorando el estimatedGear=5 OBD
      expect(evalGearGps.valueText, equals('2'));

      final container = ProviderContainer(
        overrides: [
          gForceSensorProvider.overrideWith(_TestGForceNotifier.new),
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final eco = container.read(drivingEcoProvider.notifier);
      eco.ingestTelemetrySample(
        frame: obdFrame,
        obdActive: true,
        gpsSpeedKmh: 40.0,
        speedSourceMode: SpeedSourceMode.gps,
        now: t0,
      );
      expect(
          container.read(drivingEcoProvider).liveSpeedKmh, closeTo(40.0, 0.1));
      expect(container.read(drivingEcoProvider).activeSourceLabel,
          equals('OBD+GPS'));

      final trip = container.read(tripSessionProvider.notifier);
      trip.ingestVehicleSample(
        obdFrame,
        now: t0,
        speedSourceOverride: SpeedSourceMode.gps,
      );
      expect(
          container.read(tripSessionProvider).vehicleStats['speedKmh'], isNull);
      trip.ingestGpsSpeedKmh(
        42.0,
        now: t0,
        speedSourceOverride: SpeedSourceMode.gps,
      );
      expect(
        container.read(tripSessionProvider).vehicleStats['speedKmh']?.max,
        closeTo(42.0, 0.1),
      );

      final sprint = container.read(zeroToHundredSprintProvider.notifier);
      sprint.ingestSpeedSample(
        0.0,
        now: t0,
        isObd: false,
        speedSourceOverride: SpeedSourceMode.gps,
      );
      sprint.ingestSpeedSample(
        110.0,
        now: t0.add(const Duration(seconds: 1)),
        isObd: true,
        speedSourceOverride: SpeedSourceMode.gps,
      );
      expect(
        container.read(zeroToHundredSprintProvider).liveSpeedKmh,
        closeTo(0.0, 0.1),
      );
      sprint.ingestSpeedSample(
        35.0,
        now: t0.add(const Duration(seconds: 2)),
        isObd: false,
        speedSourceOverride: SpeedSourceMode.gps,
      );
      expect(
        container.read(zeroToHundredSprintProvider).liveSpeedKmh,
        closeTo(35.0, 0.1),
      );
      expect(
          container.read(zeroToHundredSprintProvider).usingObdSpeed, isFalse);
    });

    test(
        'SpeedAutoVolumeController aplica rampa suave, respeta override manual, mute/ATT y retorno al frenar',
        () {
      final ctrl = SpeedAutoVolumeController();
      const settings = SpeedAutoVolumeSettings(
        enabled: true,
        sensitivity: SpeedVolumeSensitivity.high,
        activationSpeedKmh: 40,
      );
      final t0 = DateTime(2026, 12, 19, 15, 0, 0);
      var currentStep = 8;
      const maxStep = 15;

      // Arranque a 120 km/h: debe subir suavemente de 1 en 1 respetando cooldown
      var totalUp = 0;
      for (var i = 0; i < 16; i++) {
        final d = ctrl.evaluate(
          speedKmh: 120.0,
          hasSpeedSignal: true,
          settings: settings,
          currentSystemStep: currentStep,
          maxStep: maxStep,
          isMuted: false,
          isAttenuated: false,
          now: t0.add(Duration(seconds: i)),
        );
        if (d.stepDelta != 0) {
          currentStep = (currentStep + d.stepDelta).clamp(0, maxStep);
          totalUp += d.stepDelta;
        }
      }
      expect(totalUp, greaterThanOrEqualTo(2));
      expect(ctrl.appliedBoostSteps, equals(totalUp));

      // Bloqueado en ATT o mute
      final mutedDecision = ctrl.evaluate(
        speedKmh: 120.0,
        hasSpeedSignal: true,
        settings: settings,
        currentSystemStep: currentStep,
        maxStep: maxStep,
        isMuted: true,
        isAttenuated: false,
        now: t0.add(const Duration(seconds: 20)),
      );
      expect(mutedDecision.stepDelta, equals(0));

      final attDecision = ctrl.evaluate(
        speedKmh: 120.0,
        hasSpeedSignal: true,
        settings: settings,
        currentSystemStep: currentStep,
        maxStep: maxStep,
        isMuted: false,
        isAttenuated: true,
        now: t0.add(const Duration(seconds: 21)),
      );
      expect(attDecision.stepDelta, equals(0));

      // Usuario baja el volumen manualmente: se detecta override y no pelea durante gracia
      final manualStep = (currentStep - 2).clamp(1, maxStep);
      currentStep = manualStep;
      final afterManual = ctrl.evaluate(
        speedKmh: 120.0,
        hasSpeedSignal: true,
        settings: settings,
        currentSystemStep: currentStep,
        maxStep: maxStep,
        isMuted: false,
        isAttenuated: false,
        now: t0.add(const Duration(seconds: 25)),
      );
      expect(afterManual.manualOverrideDetected, isTrue);
      expect(afterManual.stepDelta, equals(0));

      // Al frenar a 0 km/h o perder señal, regresa los pasos aplicados
      var stepDownTotal = 0;
      for (var i = 26; i < 55; i++) {
        final d = ctrl.evaluate(
          speedKmh: 0.0,
          hasSpeedSignal: false,
          settings: settings,
          currentSystemStep: currentStep,
          maxStep: maxStep,
          isMuted: false,
          isAttenuated: false,
          now: t0.add(Duration(seconds: i)),
        );
        if (d.stepDelta != 0) {
          currentStep = (currentStep + d.stepDelta).clamp(0, maxStep);
          stepDownTotal += d.stepDelta;
        }
      }
      expect(stepDownTotal, lessThan(0));
      expect(ctrl.appliedBoostSteps, equals(0));
    });

    test(
        'resolveObdPollingConfig mantiene rsMonitorFast continuo en USB y protege BT A2DP en pestanas secundarias',
        () {
      const layout = CockpitLayoutConfig.classicRs;
      final usbMedia = resolveObdPollingConfig(
        activeTab: CockpitSectionTab.multimediaHub,
        clusterPage: CockpitClusterPage.rpmOnly,
        uiStyle: CockpitUiStyle.modern,
        isUsbTransport: true,
        rsSlotOverrides: const <String, RsMetricId>{},
        cockpitLayout: layout,
        galaEnabled: false,
        speedSourceMode: SpeedSourceMode.obd,
      );
      expect(usbMedia.profile, equals(ObdPollingProfile.rsMonitorFast));

      final usbRetroSettings = resolveObdPollingConfig(
        activeTab: CockpitSectionTab.settingsHub,
        clusterPage: CockpitClusterPage.rpmOnly,
        uiStyle: CockpitUiStyle.rsMonitor,
        isUsbTransport: true,
        rsSlotOverrides: const <String, RsMetricId>{
          'slot_a': RsMetricId.intakeMapKpa,
        },
        cockpitLayout: layout,
        galaEnabled: false,
        speedSourceMode: SpeedSourceMode.obd,
      );
      expect(usbRetroSettings.profile, equals(ObdPollingProfile.rsMonitorFast));
      expect(usbRetroSettings.extraPriorityPids, contains('010B'));

      final btMedia = resolveObdPollingConfig(
        activeTab: CockpitSectionTab.multimediaHub,
        clusterPage: CockpitClusterPage.rpmOnly,
        uiStyle: CockpitUiStyle.modern,
        isUsbTransport: false,
        rsSlotOverrides: const <String, RsMetricId>{},
        cockpitLayout: layout,
        galaEnabled: true,
        speedSourceMode: SpeedSourceMode.obd,
      );
      expect(btMedia.profile, equals(ObdPollingProfile.backgroundMinimal));

      final rpmWithGalaObd = resolveObdPollingConfig(
        activeTab: CockpitSectionTab.cockpitHud,
        clusterPage: CockpitClusterPage.rpmOnly,
        uiStyle: CockpitUiStyle.modern,
        isUsbTransport: false,
        rsSlotOverrides: const <String, RsMetricId>{},
        cockpitLayout: layout,
        galaEnabled: true,
        speedSourceMode: SpeedSourceMode.obd,
      );
      expect(rpmWithGalaObd.profile, equals(ObdPollingProfile.rpmOnly));
      expect(rpmWithGalaObd.extraPriorityPids, contains('010D'));

      final rpmWithGalaGps = resolveObdPollingConfig(
        activeTab: CockpitSectionTab.cockpitHud,
        clusterPage: CockpitClusterPage.rpmOnly,
        uiStyle: CockpitUiStyle.modern,
        isUsbTransport: false,
        rsSlotOverrides: const <String, RsMetricId>{},
        cockpitLayout: layout,
        galaEnabled: true,
        speedSourceMode: SpeedSourceMode.gps,
      );
      expect(rpmWithGalaGps.extraPriorityPids.contains('010D'), isFalse);
    });

    test('computeSpectrumBands responde a volumen y devuelve ceros en reposo',
        () {
      final silent = computeSpectrumBands(
        barCount: 16,
        timeSec: 1.2,
        volumeGain: 0.0,
        trackSeed: 42,
      );
      expect(silent.length, equals(16));
      expect(silent.every((v) => v == 0.0), isTrue);

      final loud = computeSpectrumBands(
        barCount: 16,
        timeSec: 1.2,
        volumeGain: 0.9,
        trackSeed: 42,
      );
      final quiet = computeSpectrumBands(
        barCount: 16,
        timeSec: 1.2,
        volumeGain: 0.25,
        trackSeed: 42,
      );
      expect(loud.length, equals(16));
      expect(loud.every((v) => v >= 0.0 && v <= 1.0), isTrue);
      final loudAvg = loud.reduce((a, b) => a + b) / loud.length;
      final quietAvg = quiet.reduce((a, b) => a + b) / quiet.length;
      expect(loudAvg, greaterThan(quietAvg));
    });

    testWidgets(
        'MultimediaHubScreen renderiza espectro sin overflow y ejecuta gestos tactiles en RS Modern y R.S. Monitor',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const launcherChannel =
          MethodChannel('com.renaultsport.clio172/launcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final mediaCommands = <String>[];

      messenger.setMockMethodCallHandler(
        launcherChannel,
        (MethodCall call) async {
          if (call.method == 'getSystemMediaSession') {
            return <String, dynamic>{
              'hasPermission': true,
              'hasActiveSession': true,
              'title': 'Turbo Test Track',
              'artist': 'RS Soundlab',
              'album': 'Clio 172',
              'durationMs': 180000,
              'positionMs': 45000,
              'isPlaying': true,
              'sourcePackage': 'com.spotify.music',
              'sourceAppName': 'Spotify',
              'volume': <String, dynamic>{
                'current': 8,
                'max': 15,
                'percent': 8 / 15.0,
                'isMuted': false,
                'isVolumeFixed': false,
                'isHeadUnit': false,
              },
            };
          }
          if (call.method == 'sendMediaKey') {
            final cmd = ((call.arguments as Map<dynamic, dynamic>?)?['command']
                    as String?) ??
                '';
            mediaCommands.add(cmd);
            return null;
          }
          if (call.method == 'getVolumeState' ||
              call.method == 'adjustVolumeStep') {
            return <String, dynamic>{
              'current': 8,
              'max': 15,
              'percent': 8 / 15.0,
              'isMuted': false,
              'isVolumeFixed': false,
              'isHeadUnit': false,
            };
          }
          if (call.method == 'getWindowBrightness') return 0.7;
          if (call.method == 'setWindowBrightness') {
            return (call.arguments as Map<dynamic, dynamic>?)?['level'] ?? 0.7;
          }
          return null;
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(launcherChannel, null),
      );

      for (final isRetro in <bool>[false, true]) {
        mediaCommands.clear();
        final theme =
            isRetro ? AppTheme.rsMonitorTheme : AppTheme.nightStageTheme;
        tester.view.physicalSize = const Size(1024, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cockpitTabProvider.overrideWith(_TestMultimediaTabNotifier.new),
            ],
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(12),
                  child: MultimediaHubScreen(),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));

        expect(find.byType(MultimediaSpectrumWidget), findsOneWidget);
        expect(tester.takeException(), isNull);

        final center = tester.getCenter(find.byType(Card).first);
        final gestureOrigin = Offset(center.dx, center.dy - 90);

        // Swipe izquierda (fuera del Slider) -> next
        await tester.dragFrom(gestureOrigin, const Offset(-160, 0));
        await tester.pump(const Duration(milliseconds: 300));
        expect(mediaCommands, contains('next'));

        // Swipe derecha (fuera del Slider) -> previous
        await tester.dragFrom(gestureOrigin, const Offset(160, 0));
        await tester.pump(const Duration(milliseconds: 300));
        expect(mediaCommands, contains('previous'));

        // Doble toque -> play_pause
        await tester.tapAt(gestureOrigin);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tapAt(gestureOrigin);
        await tester.pump(const Duration(milliseconds: 1000));
        expect(mediaCommands, contains('play_pause'));
      }
    });

    test(
        'MultimediaDspShortcutConfig y AppSettingsState serializan con defaults visibles y vacios',
        () {
      final legacy = AppSettingsState.fromJson(<String, dynamic>{});
      expect(legacy.multimediaDspShortcut.visible, isTrue);
      expect(legacy.multimediaDspShortcut.isConfigured, isFalse);
      expect(legacy.multimediaDspShortcut.appKey, isEmpty);

      final configured = legacy.copyWith(
        multimediaDspShortcut: const MultimediaDspShortcutConfig(
          visible: true,
          packageName: 'com.ts.MainUI',
          activityName: 'com.ts.MainUI.DspActivity',
          appLabel: 'DSP Pro',
        ),
      );
      final decoded = AppSettingsState.fromJson(configured.toJson());
      expect(decoded.multimediaDspShortcut.visible, isTrue);
      expect(decoded.multimediaDspShortcut.isConfigured, isTrue);
      expect(
        decoded.multimediaDspShortcut.appKey,
        equals('com.ts.MainUI/com.ts.MainUI.DspActivity'),
      );
      expect(decoded.multimediaDspShortcut.appLabel, equals('DSP Pro'));

      final hiddenCleared = decoded.multimediaDspShortcut.copyWith(
        visible: false,
        clearApp: true,
      );
      expect(hiddenCleared.visible, isFalse);
      expect(hiddenCleared.isConfigured, isFalse);
      expect(hiddenCleared.packageName, isNull);
    });

    test(
        'InstalledCabinApp clasifica apps DSP/Audio y Navegacion y empata claves legacy',
        () {
      const dsp = InstalledCabinApp(
        packageName: 'com.ts.MainUI',
        activityName: 'com.ts.MainUI.EqActivity',
        label: 'Car DSP Equalizer',
      );
      const nav = InstalledCabinApp(
        packageName: 'com.waze',
        label: 'Waze',
      );
      const other = InstalledCabinApp(
        packageName: 'com.android.settings',
        label: 'Settings',
      );

      expect(dsp.isAudioOrDspApp, isTrue);
      expect(dsp.isNavigationApp, isFalse);
      expect(dsp.matchesStoredKey('com.ts.MainUI'), isTrue);
      expect(
        dsp.matchesStoredKey('com.ts.MainUI/com.ts.MainUI.EqActivity'),
        isTrue,
      );
      expect(
        dsp.matchesStoredKey('com.ts.MainUI/com.ts.MainUI.RadioActivity'),
        isFalse,
      );
      expect(nav.isNavigationApp, isTrue);
      expect(other.isAudioOrDspApp, isFalse);
      expect(other.isNavigationApp, isFalse);
    });

    test(
        'CabinLauncherNotifier soporta multi-actividad, hasta 24 favoritas, reorden y 6 recientes',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_cabin_favorite_apps_v2': <String>['com.legacy.app'],
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(cabinLauncherProvider.notifier);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        container.read(cabinLauncherProvider).favoritePackages,
        contains('com.legacy.app'),
      );

      // Multi-actividad bajo mismo paquete se mantiene independiente
      await notifier.toggleFavorite('com.ts.MainUI/com.ts.MainUI.DspActivity');
      await notifier
          .toggleFavorite('com.ts.MainUI/com.ts.MainUI.RadioActivity');
      expect(
        container.read(cabinLauncherProvider).favoritePackages,
        hasLength(3),
      );

      // Llenar hasta 24 y comprobar limite exacto
      for (var i = 0; i < 25; i++) {
        await notifier.toggleFavorite('com.example.app$i');
      }
      final favs = container.read(cabinLauncherProvider).favoritePackages;
      expect(favs.length, equals(CabinLauncherNotifier.maxFavorites));

      // Reordenar y mover al inicio
      final second = favs[1];
      await notifier.moveFavorite(1, 0);
      expect(
        container.read(cabinLauncherProvider).favoritePackages.first,
        equals(second),
      );
      final tenth = container.read(cabinLauncherProvider).favoritePackages[10];
      await notifier.moveFavoriteToFront(tenth);
      expect(
        container.read(cabinLauncherProvider).favoritePackages.first,
        equals(tenth),
      );

      // Recientes max 6 sin duplicados
      for (var i = 0; i < 8; i++) {
        await notifier.recordRecentLaunch('com.recent.app$i');
      }
      await notifier.recordRecentLaunch('com.recent.app3');
      final recents = container.read(cabinLauncherProvider).recentAppKeys;
      expect(recents.length, equals(CabinLauncherNotifier.maxRecentApps));
      expect(recents.first, equals('com.recent.app3'));
      expect(recents.where((e) => e == 'com.recent.app3').length, equals(1));
    });

    testWidgets(
        'MultimediaHubScreen permite configurar y lanzar boton DSP/App y ocultarlo desde ajustes',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const launcherChannel =
          MethodChannel('com.renaultsport.clio172/launcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Map<dynamic, dynamic>? lastLaunchArgs;

      messenger.setMockMethodCallHandler(
        launcherChannel,
        (MethodCall call) async {
          if (call.method == 'getSystemMediaSession') {
            return <String, dynamic>{
              'hasPermission': true,
              'hasActiveSession': true,
              'title': 'Audio Track',
              'artist': 'Artist',
              'album': 'Album',
              'durationMs': 180000,
              'positionMs': 10000,
              'isPlaying': false,
              'sourcePackage': 'com.spotify.music',
              'sourceAppName': 'Spotify',
              'volume': <String, dynamic>{
                'current': 8,
                'max': 15,
                'percent': 8 / 15.0,
                'isMuted': false,
                'isVolumeFixed': false,
                'isHeadUnit': false,
              },
            };
          }
          if (call.method == 'getInstalledLaunchableApps') {
            return <Map<String, dynamic>>[
              <String, dynamic>{
                'packageName': 'com.android.calculator2',
                'activityName': 'com.android.calculator2.Calculator',
                'label': 'Calculator',
              },
              <String, dynamic>{
                'packageName': 'com.ts.MainUI',
                'activityName': 'com.ts.MainUI.DspActivity',
                'label': 'HeadUnit DSP',
              },
            ];
          }
          if (call.method == 'launchExternalApp') {
            lastLaunchArgs = call.arguments as Map<dynamic, dynamic>?;
            return true;
          }
          if (call.method == 'getVolumeState') {
            return <String, dynamic>{
              'current': 8,
              'max': 15,
              'percent': 8 / 15.0,
              'isMuted': false,
              'isVolumeFixed': false,
              'isHeadUnit': false,
            };
          }
          return null;
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(launcherChannel, null),
      );

      tester.view.physicalSize = const Size(1024, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          cockpitTabProvider.overrideWith(_TestMultimediaTabNotifier.new),
        ],
      );
      var containerDisposed = false;
      addTearDown(() {
        if (!containerDisposed) {
          container.dispose();
        }
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.nightStageTheme,
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(12),
                child: MultimediaHubScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      final dspBtn =
          find.byKey(const ValueKey<String>('multimedia_dsp_shortcut_button'));
      expect(dspBtn, findsOneWidget);

      // Vacío inicialmente: al tocar abre selector de apps
      await tester.tap(dspBtn);
      await tester.pumpAndSettle();
      expect(find.text('HeadUnit DSP'), findsOneWidget);
      expect(find.text('Calculator'), findsOneWidget);

      // Seleccionar HeadUnit DSP
      await tester.tap(find.text('HeadUnit DSP'));
      await tester.pumpAndSettle();
      expect(
        container.read(appSettingsProvider).multimediaDspShortcut.appKey,
        equals('com.ts.MainUI/com.ts.MainUI.DspActivity'),
      );

      // Segundo toque lanza la actividad exacta
      await tester.tap(dspBtn);
      await tester.pump(const Duration(milliseconds: 120));
      expect(lastLaunchArgs?['packageName'], equals('com.ts.MainUI'));
      expect(
        lastLaunchArgs?['activityName'],
        equals('com.ts.MainUI.DspActivity'),
      );

      // Ocultar desde ajustes
      await container
          .read(appSettingsProvider.notifier)
          .setMultimediaDspShortcutVisible(false);
      await tester.pump(const Duration(milliseconds: 120));
      expect(dspBtn, findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      containerDisposed = true;
      container.dispose();
    });

    testWidgets(
        'showCabinAppsDrawerSheet scrollea 14 favoritas en 800x480, busca y reordena en RS Modern y R.S. Monitor',
        (WidgetTester tester) async {
      final installed = List<Map<String, dynamic>>.generate(
        16,
        (i) => <String, dynamic>{
          'packageName': 'com.car.app$i',
          'activityName': 'com.car.app$i.MainActivity',
          'label': i == 15 ? 'Car DSP Pro' : 'App ${i + 1}',
        },
      );
      final initialFavs = List<String>.generate(
        14,
        (i) => 'com.car.app$i/com.car.app$i.MainActivity',
      );
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_cabin_favorite_apps_v2': initialFavs,
      });

      const launcherChannel =
          MethodChannel('com.renaultsport.clio172/launcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        launcherChannel,
        (MethodCall call) async {
          if (call.method == 'getInstalledLaunchableApps') return installed;
          if (call.method == 'launchExternalApp') return true;
          return null;
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(launcherChannel, null),
      );

      for (final isRetro in <bool>[false, true]) {
        tester.view.physicalSize = const Size(800, 480);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme:
                  isRetro ? AppTheme.rsMonitorTheme : AppTheme.nightStageTheme,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: ElevatedButton(
                      onPressed: () => showCabinAppsDrawerSheet(ctx),
                      child: const Text('OPEN LAUNCHER'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text('OPEN LAUNCHER'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('launcher_tab_favorites')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('launcher_tab_all')),
          findsOneWidget,
        );

        // Scroll real hasta la favorita #14 dentro del CustomScrollView
        final lastFavLabel = isRetro ? 'APP 14' : 'App 14';
        final verticalScrollable = find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text(lastFavLabel),
          220,
          scrollable: verticalScrollable,
        );
        expect(find.text(lastFavLabel), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Activar modo ordenar y verificar controles sin overflow
        await tester
            .tap(find.byKey(const ValueKey<String>('launcher_sort_toggle')));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.chevron_right_rounded), findsWidgets);
        expect(tester.takeException(), isNull);

        // Búsqueda global encuentra app no favorita
        await tester.enterText(find.byType(TextField), 'dsp');
        await tester.pumpAndSettle();
        expect(
            find.text(isRetro ? 'CAR DSP PRO' : 'Car DSP Pro'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Cerrar sheet antes de la siguiente iteración
        await tester.tap(find.byIcon(Icons.close_rounded).first);
        await tester.pumpAndSettle();
      }
    });

    test(
        'OpenHeadunitSettings y AppSettingsState serializan con defaults retrocompatibles',
        () {
      final legacy = AppSettingsState.fromJson(<String, dynamic>{});
      expect(legacy.openHeadunit.showDockTab, isTrue);
      expect(legacy.openHeadunit.showTurnByTurnHud, isTrue);
      expect(legacy.openHeadunit.autoSyncNightMode, isTrue);
      expect(legacy.openHeadunit.launchSplitScreenByDefault, isFalse);
      expect(legacy.openHeadunit.enableMediaKeyBridge, isTrue);
      expect(legacy.openHeadunit.autoConnectBackground, isFalse);
      expect(legacy.openHeadunit.defaultTargetHost, isEmpty);

      final modified = legacy.copyWith(
        openHeadunit: const OpenHeadunitSettings(
          showDockTab: false,
          showTurnByTurnHud: false,
          autoSyncNightMode: false,
          launchSplitScreenByDefault: true,
          enableMediaKeyBridge: false,
          autoConnectBackground: true,
          defaultTargetHost: '  192.168.43.1  ',
        ),
      );
      final decoded = AppSettingsState.fromJson(modified.toJson());
      expect(decoded.openHeadunit.showDockTab, isFalse);
      expect(decoded.openHeadunit.showTurnByTurnHud, isFalse);
      expect(decoded.openHeadunit.autoSyncNightMode, isFalse);
      expect(decoded.openHeadunit.launchSplitScreenByDefault, isTrue);
      expect(decoded.openHeadunit.enableMediaKeyBridge, isFalse);
      expect(decoded.openHeadunit.autoConnectBackground, isTrue);
      expect(decoded.openHeadunit.defaultTargetHost, equals('192.168.43.1'));
    });

    test(
        'OpenHeadunit models parsean sesion, navegacion turn-by-turn, tema y destino IP/MAC/Nombre',
        () {
      final session = OpenHeadunitSessionState.fromChannelMap(<String, dynamic>{
        'state': 'projecting',
        'transport': 'wifi',
        'reason': '',
        'uptime_ms': 125000,
        'receivedAtMs': 999,
      });
      expect(session.phase, equals(OpenHeadunitSessionPhase.projecting));
      expect(session.transport, equals(OpenHeadunitTransport.wifi));
      expect(session.isActive, isTrue);
      expect(session.isProjecting, isTrue);
      expect(session.formattedUptime, equals('02:05'));

      final nav = OpenHeadunitNavGuidance.fromChannelMap(<String, dynamic>{
        'distance_meters': 250,
        'time_seconds': 25,
        'road': 'Av. Reforma',
        'current_road': 'Av. Insurgentes',
        'destination': 'Autódromo',
        'next_event_type': 4,
        'action_text': 'Gira a la derecha',
        'turn_side': 2,
        'total_distance_meters': 5400,
        'total_time_seconds': 720,
        'estimated_arrival': '18:45',
        'receivedAtMs': 1234,
      });
      expect(nav.hasActiveGuidance, isTrue);
      expect(nav.formattedNextDistance, equals('250 m'));
      expect(nav.formattedTotalDistance, equals('5.4 km'));
      expect(nav.formattedRemainingTime, equals('12 min'));
      expect(nav.maneuverIcon, equals(Icons.turn_right_rounded));

      expect(resolveOpenHeadunitNightMode(ThemeMode.light), equals('day'));
      expect(resolveOpenHeadunitNightMode(ThemeMode.dark), equals('night'));
      expect(resolveOpenHeadunitNightMode(ThemeMode.system), equals('auto'));

      expect(classifyOpenHeadunitConnectTarget(''), isEmpty);
      expect(
        classifyOpenHeadunitConnectTarget('192.168.1.25'),
        equals(<String, dynamic>{'ip': '192.168.1.25'}),
      );
      expect(
        classifyOpenHeadunitConnectTarget('aa:bb:cc:dd:ee:ff'),
        equals(<String, dynamic>{'mac': 'AA:BB:CC:DD:EE:FF'}),
      );
      expect(
        classifyOpenHeadunitConnectTarget('Pixel 8 Pro'),
        equals(<String, dynamic>{'device_name': 'Pixel 8 Pro'}),
      );
    });

    test(
        'OpenHeadunitNotifier envia comandos AutomationReceiver, parsea QUERY_STATE y procesa broadcasts en vivo',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final sentCalls = <MethodCall>[];

      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        sentCalls.add(call);
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': true,
            'versionName': '4.3.0-beta1',
            'zlinkDetected': true,
            'session': <String, dynamic>{},
            'navigation': <String, dynamic>{},
          };
        }
        if (call.method == 'setMediaKeyBridgeEnabled') return true;
        if (call.method == 'sendCommand') {
          final args = call.arguments as Map<dynamic, dynamic>?;
          final action = args?['action'] as String?;
          if (action == OpenHeadunitNotifier.actionQueryState) {
            return <String, dynamic>{
              'sent': true,
              'ok': true,
              'resultCode': 0,
              'replyJson': jsonEncode(<String, dynamic>{
                'state': 'connected',
                'transport': 'usb',
                'uptime_ms': 42000,
              }),
            };
          }
          return <String, dynamic>{
            'sent': true,
            'ok': true,
            'resultCode': 0,
            'replyJson': '{"ok":true}',
          };
        }
        if (call.method == 'launchApp') return true;
        if (call.method == 'sendMediaKey') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(openHeadunitProvider.notifier);
      await notifier.refreshStatus(queryLiveState: true);

      final loaded = container.read(openHeadunitProvider);
      expect(loaded.isInstalled, isTrue);
      expect(loaded.installedVersion, equals('4.3.0-beta1'));
      expect(loaded.zlinkDetected, isTrue);
      expect(loaded.session.phase, equals(OpenHeadunitSessionPhase.connected));
      expect(loaded.session.transport, equals(OpenHeadunitTransport.usb));

      expect(await notifier.connect(target: '192.168.1.44'), isTrue);
      expect(await notifier.syncNightMode(ThemeMode.dark), isTrue);
      expect(await notifier.raiseProjection(splitScreen: false), isTrue);
      expect(await notifier.sendMediaKey('next'), isTrue);

      final commandActions = sentCalls
          .where((c) => c.method == 'sendCommand')
          .map((c) => (c.arguments as Map<dynamic, dynamic>?)?['action'])
          .toList();
      expect(commandActions, contains(OpenHeadunitNotifier.actionQueryState));
      expect(commandActions, contains(OpenHeadunitNotifier.actionConnect));
      expect(commandActions, contains(OpenHeadunitNotifier.actionSetNightMode));
      expect(
        commandActions,
        contains(OpenHeadunitNotifier.actionRaiseProjection),
      );

      // Simular broadcast SESSION_STATE y NAVIGATION_UPDATE en vivo
      notifier.ingestSessionMap(<String, dynamic>{
        'state': 'projecting',
        'transport': 'wifi',
        'uptime_ms': 90000,
        'receivedAtMs': DateTime.now().millisecondsSinceEpoch + 5000,
      });
      notifier.ingestNavigationMap(<String, dynamic>{
        'distance_meters': 400,
        'road': 'Calle 10',
        'action_text': 'Gira a la izquierda',
        'turn_side': 1,
        'next_event_type': 4,
        'receivedAtMs': DateTime.now().millisecondsSinceEpoch + 5000,
      });
      expect(container.read(openHeadunitProvider).session.isProjecting, isTrue);
      expect(
        container.read(openHeadunitProvider).navigation.road,
        equals('Calle 10'),
      );

      notifier.dismissNavBanner();
      expect(container.read(openHeadunitProvider).navBannerDismissed, isTrue);
      notifier.ingestNavigationMap(<String, dynamic>{
        'distance_meters': 150,
        'road': 'Av. Central',
        'action_text': 'Sigue recto',
        'turn_side': 3,
        'next_event_type': 14,
        'receivedAtMs': DateTime.now().millisecondsSinceEpoch + 6000,
      });
      expect(container.read(openHeadunitProvider).navBannerDismissed, isFalse);
    });

    testWidgets(
        'AndroidAutoHubScreen renderiza estados no instalado, listo y proyectando sin overflow en RS Modern y R.S. Monitor',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var installed = false;
      var sessionState = 'disconnected';
      var zlink = false;

      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': installed,
            'versionName': installed ? '4.3.0-beta1' : null,
            'zlinkDetected': zlink,
            'session': installed
                ? <String, dynamic>{
                    'state': sessionState,
                    'transport': 'wifi',
                    'uptime_ms': sessionState == 'projecting' ? 65000 : 0,
                    'receivedAtMs': 5000,
                  }
                : <String, dynamic>{},
            'navigation': <String, dynamic>{},
          };
        }
        if (call.method == 'setMediaKeyBridgeEnabled') return true;
        if (call.method == 'sendCommand') {
          return <String, dynamic>{'sent': true, 'ok': true, 'resultCode': 0};
        }
        if (call.method == 'openReleasesPage' || call.method == 'launchApp') {
          return true;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      tester.view.physicalSize = const Size(800, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final isRetro in <bool>[false, true]) {
        final theme =
            isRetro ? AppTheme.rsMonitorTheme : AppTheme.nightStageTheme;
        final container = ProviderContainer();
        var disposed = false;
        addTearDown(() {
          if (!disposed) container.dispose();
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(10),
                  child: AndroidAutoHubScreen(),
                ),
              ),
            ),
          ),
        );

        // No instalado
        installed = false;
        zlink = false;
        await container
            .read(openHeadunitProvider.notifier)
            .refreshStatus(queryLiveState: false);
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.byKey(const ValueKey<String>('ohu_download_button')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Instalado en espera (vista TBT simplificada)
        installed = true;
        zlink = true;
        sessionState = 'disconnected';
        await container
            .read(openHeadunitProvider.notifier)
            .refreshStatus(queryLiveState: false);
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.byKey(const ValueKey<String>('ohu_raise_or_open_button')),
          findsOneWidget,
        );
        expect(find.byType(AaAnimatedManeuverArrow), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Proyectando con maniobra Turn-by-Turn animada activa
        sessionState = 'projecting';
        container.read(openHeadunitProvider.notifier).ingestSessionMap(
          <String, dynamic>{
            'state': 'projecting',
            'transport': 'wifi',
            'uptime_ms': 65000,
            'receivedAtMs': 9000,
          },
        );
        container.read(openHeadunitProvider.notifier).ingestNavigationMap(
          <String, dynamic>{
            'distance_meters': 120,
            'road': 'Av. Patria',
            'action_text': 'Gira a la derecha',
            'turn_side': 2,
            'next_event_type': 4,
            'total_distance_meters': 3100,
            'total_time_seconds': 420,
            'estimated_arrival': '19:12',
            'receivedAtMs': 9500,
          },
        );
        await tester.pump(const Duration(milliseconds: 450));
        expect(
          find.text(isRetro ? 'AV. PATRIA' : 'Av. Patria'),
          findsOneWidget,
        );
        expect(find.byType(AaAnimatedManeuverArrow), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        disposed = true;
        container.dispose();
      }
    });

    testWidgets(
        'CockpitCardType.turnByTurn serializa y CockpitTurnByTurnCard renderiza maniobra animada sin overflow en RS Modern y R.S. Monitor',
        (WidgetTester tester) async {
      const preset = CockpitLayoutConfig.turnByTurnMedia;
      final roundtrip = CockpitLayoutConfig.fromJson(preset.toJson());
      expect(roundtrip.topSideCard, equals(CockpitCardType.mediaControl));
      expect(roundtrip.bottomSideCard, equals(CockpitCardType.turnByTurn));

      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': true,
            'versionName': '4.3.0-beta1',
            'zlinkDetected': false,
            'session': <String, dynamic>{
              'state': 'projecting',
              'transport': 'wifi',
              'uptime_ms': 10000,
              'receivedAtMs': 1000,
            },
            'navigation': <String, dynamic>{},
          };
        }
        if (call.method == 'setMediaKeyBridgeEnabled') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      tester.view.physicalSize = const Size(800, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final isRetro in <bool>[false, true]) {
        final theme =
            isRetro ? AppTheme.rsMonitorTheme : AppTheme.nightStageTheme;
        final container = ProviderContainer();
        var disposed = false;
        addTearDown(() {
          if (!disposed) container.dispose();
        });
        var swapped = false;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 220,
                    height: 200,
                    child: isRetro
                        ? const AaAnimatedTurnByTurnView(
                            compact: true,
                            showOpenHeadunitButton: false,
                          )
                        : CockpitTurnByTurnCard(
                            onRequestChangeCard: () => swapped = true,
                          ),
                  ),
                ),
              ),
            ),
          ),
        );

        await container
            .read(openHeadunitProvider.notifier)
            .refreshStatus(queryLiveState: false);
        container.read(openHeadunitProvider.notifier).ingestNavigationMap(
          <String, dynamic>{
            'distance_meters': 240,
            'road': 'Glorieta Minerva',
            'action_text': '2da salida',
            'turn_side': 2,
            'next_event_type': 13,
            'turn_number': 2,
            'total_distance_meters': 6500,
            'total_time_seconds': 660,
            'receivedAtMs': 7000,
          },
        );
        await tester.pump(const Duration(milliseconds: 450));

        expect(find.byType(AaAnimatedManeuverArrow), findsOneWidget);
        expect(
          find.text(isRetro ? 'GLORIETA MINERVA' : 'Glorieta Minerva'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        if (!isRetro) {
          await tester.tap(
            find.byKey(const ValueKey<String>('cockpit_tbt_swap_button')),
          );
          await tester.pump(const Duration(milliseconds: 50));
          expect(swapped, isTrue);
        }

        await tester.pumpWidget(const SizedBox.shrink());
        disposed = true;
        container.dispose();
      }
    });

    testWidgets(
        'AaTurnByTurnBanner se oculta automaticamente cuando la tarjeta TBT ya esta visible en Cockpit',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': true,
            'versionName': '4.3.0-beta1',
            'zlinkDetected': false,
            'session': <String, dynamic>{},
            'navigation': <String, dynamic>{},
          };
        }
        if (call.method == 'setMediaKeyBridgeEnabled') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final container = ProviderContainer();
      var disposed = false;
      addTearDown(() {
        if (!disposed) container.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.nightStageTheme,
            home: const Scaffold(
              body: Column(
                children: [
                  AaTurnByTurnBanner(),
                  Expanded(child: SizedBox()),
                ],
              ),
            ),
          ),
        ),
      );

      await container
          .read(openHeadunitProvider.notifier)
          .refreshStatus(queryLiveState: false);
      container.read(openHeadunitProvider.notifier).ingestNavigationMap(
        <String, dynamic>{
          'distance_meters': 350,
          'road': 'Av. Lopez Mateos',
          'action_text': 'Continua recto',
          'turn_side': 3,
          'next_event_type': 14,
          'receivedAtMs': 8000,
        },
      );
      await tester.pump(const Duration(milliseconds: 120));

      final banner = find.byKey(const ValueKey<String>('aa_tbt_banner'));
      expect(banner, findsOneWidget);

      // En RS Modern con tarjeta turnByTurn en Cockpit -> se oculta
      await container
          .read(appSettingsProvider.notifier)
          .applyCockpitPreset(CockpitLayoutConfig.turnByTurnMedia);
      await tester.pump(const Duration(milliseconds: 120));
      expect(banner, findsNothing);

      // Al volver a R.S. Monitor con panel gForces -> reaparece; al pasar a turnByTurn -> se oculta
      await container
          .read(cockpitUiStyleProvider.notifier)
          .setStyle(CockpitUiStyle.rsMonitor);
      await tester.pump(const Duration(milliseconds: 120));
      expect(banner, findsOneWidget);

      await container
          .read(rsInstrumentsRightPanelProvider.notifier)
          .setPanel(RsInstrumentsRightPanel.turnByTurn);
      await tester.pump(const Duration(milliseconds: 120));
      expect(banner, findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      disposed = true;
      container.dispose();
    });

    testWidgets(
        'AaTurnByTurnBanner muestra maniobra en RS Modern y R.S. Monitor, eleva proyeccion y permite descartar',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var raised = false;

      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': true,
            'versionName': '4.3.0-beta1',
            'zlinkDetected': false,
            'session': <String, dynamic>{
              'state': 'projecting',
              'transport': 'wifi',
              'uptime_ms': 20000,
              'receivedAtMs': 1000,
            },
            'navigation': <String, dynamic>{},
          };
        }
        if (call.method == 'setMediaKeyBridgeEnabled') return true;
        if (call.method == 'sendCommand') {
          final args = call.arguments as Map<dynamic, dynamic>?;
          if (args?['action'] == OpenHeadunitNotifier.actionRaiseProjection) {
            raised = true;
          }
          return <String, dynamic>{'sent': true, 'ok': true, 'resultCode': 0};
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      tester.view.physicalSize = const Size(800, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final isRetro in <bool>[false, true]) {
        raised = false;
        final theme =
            isRetro ? AppTheme.rsMonitorTheme : AppTheme.nightStageTheme;
        final container = ProviderContainer();
        var disposed = false;
        addTearDown(() {
          if (!disposed) container.dispose();
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(10),
                  child: Column(
                    children: [
                      AaTurnByTurnBanner(),
                      Expanded(child: SizedBox()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await container
            .read(openHeadunitProvider.notifier)
            .refreshStatus(queryLiveState: false);
        container.read(openHeadunitProvider.notifier).ingestNavigationMap(
          <String, dynamic>{
            'distance_meters': 300,
            'road': 'Av. Vallarta',
            'action_text': 'Gira a la derecha',
            'turn_side': 2,
            'next_event_type': 4,
            'total_distance_meters': 4200,
            'total_time_seconds': 540,
            'receivedAtMs': 5000,
          },
        );
        await tester.pump(const Duration(milliseconds: 100));

        final banner = find.byKey(const ValueKey<String>('aa_tbt_banner'));
        expect(banner, findsOneWidget);
        expect(
          find.text(isRetro ? 'AV. VALLARTA' : 'Av. Vallarta'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(banner);
        await tester.pump(const Duration(milliseconds: 100));
        expect(raised, isTrue);

        await tester
            .tap(find.byKey(const ValueKey<String>('aa_tbt_dismiss_button')));
        await tester.pump(const Duration(milliseconds: 100));
        expect(banner, findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        disposed = true;
        container.dispose();
      }
    });

    test(
        'OpenHeadunit QUERY_STATE reconoce TransportStarted/connected y raiseProjection evita relanzar MainActivity',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var launchAppCalls = 0;
      var raiseCalls = 0;

      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': true,
            'versionName': '4.3.0-beta1',
            'zlinkDetected': false,
            'session': <String, dynamic>{},
            'navigation': <String, dynamic>{},
            'call': <String, dynamic>{},
          };
        }
        if (call.method == 'setMediaKeyBridgeEnabled') return true;
        if (call.method == 'launchApp') {
          launchAppCalls++;
          return true;
        }
        if (call.method == 'sendCommand') {
          final args = call.arguments as Map<dynamic, dynamic>?;
          final action = args?['action'] as String?;
          if (action == OpenHeadunitNotifier.actionQueryState) {
            return <String, dynamic>{
              'sent': true,
              'ok': true,
              'resultCode': 0,
              'replyJson': jsonEncode(<String, dynamic>{
                'connected': true,
                'wireless': true,
                'state': 'TransportStarted',
              }),
            };
          }
          if (action == OpenHeadunitNotifier.actionRaiseProjection) {
            raiseCalls++;
            return <String, dynamic>{
              'sent': true,
              'ok': true,
              'resultCode': 0,
            };
          }
        }
        return <String, dynamic>{'sent': true, 'ok': true, 'resultCode': 0};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(openHeadunitProvider.notifier);
      await notifier.refreshStatus(queryLiveState: false);
      expect(container.read(openHeadunitProvider).session.isActive, isFalse);

      // raiseProjection consulta QUERY_STATE real, detecta TransportStarted y usa ACTION_RAISE_PROJECTION
      expect(await notifier.raiseProjection(splitScreen: false), isTrue);
      expect(raiseCalls, equals(1));
      expect(launchAppCalls, equals(0));
      expect(container.read(openHeadunitProvider).session.isProjecting, isTrue);
      expect(
        container.read(openHeadunitProvider).session.transport,
        equals(OpenHeadunitTransport.wifi),
      );
    });

    test(
        'OpenHeadunitNotifier soporta conexion no_ui, Voice Assist, llamadas Answer/End y navigateToDestination',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];

      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call);
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': true,
            'versionName': '4.3.0-beta1',
            'zlinkDetected': false,
            'session': <String, dynamic>{},
            'navigation': <String, dynamic>{},
            'call': <String, dynamic>{},
          };
        }
        if (call.method == 'sendCommand') {
          return <String, dynamic>{'sent': true, 'ok': true, 'resultCode': 0};
        }
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(openHeadunitProvider.notifier);
      expect(
        await notifier.connectInBackground(target: 'AA:BB:CC:DD:EE:FF'),
        isTrue,
      );
      expect(await notifier.triggerVoiceAssistant(), isTrue);
      expect(await notifier.answerCall(), isTrue);
      expect(await notifier.endCall(), isTrue);
      expect(
        await notifier.navigateToDestination(
          lat: 20.6736,
          lng: -103.344,
          label: 'Gasolinera RS',
        ),
        isTrue,
      );

      final connectCall = calls.firstWhere(
        (c) =>
            c.method == 'sendCommand' &&
            (c.arguments as Map<dynamic, dynamic>?)?['action'] ==
                OpenHeadunitNotifier.actionConnect,
      );
      final connectExtras = ((connectCall.arguments
          as Map<dynamic, dynamic>)['extras'] as Map<dynamic, dynamic>);
      expect(connectExtras['no_ui'], isTrue);
      expect(connectExtras['mac'], equals('AA:BB:CC:DD:EE:FF'));

      final aaKeys = calls
          .where((c) => c.method == 'sendAaKey')
          .map((c) => (c.arguments as Map<dynamic, dynamic>)['key'])
          .toList();
      expect(
          aaKeys, equals(<String>['voice_assist', 'call_answer', 'call_end']));

      final navCall =
          calls.firstWhere((c) => c.method == 'navigateToDestination');
      final navArgs = navCall.arguments as Map<dynamic, dynamic>;
      expect(navArgs['lat'], equals(20.6736));
      expect(navArgs['lng'], equals(-103.344));
      expect(navArgs['label'], equals('Gasolinera RS'));
    });

    testWidgets(
        'OpenHeadunitNavGuidance formatea time_seconds y AaAnimatedTurnByTurnView muestra current_road, segundos y angulo sin overflow',
        (WidgetTester tester) async {
      const shortNav = OpenHeadunitNavGuidance(timeSeconds: 25);
      const longNav = OpenHeadunitNavGuidance(timeSeconds: 80);
      expect(shortNav.formattedNextTime, equals('25 s'));
      expect(longNav.formattedNextTime, equals('1 min 20 s'));

      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': true,
            'versionName': '4.3.0-beta1',
            'zlinkDetected': false,
            'session': <String, dynamic>{
              'state': 'projecting',
              'transport': 'wifi',
              'uptime_ms': 15000,
              'receivedAtMs': 1000,
            },
            'navigation': <String, dynamic>{},
            'call': <String, dynamic>{},
          };
        }
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      tester.view.physicalSize = const Size(800, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer();
      var disposed = false;
      addTearDown(() {
        if (!disposed) container.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.rsMonitorTheme,
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(10),
                child: AaAnimatedTurnByTurnView(
                  compact: false,
                  showOpenHeadunitButton: true,
                ),
              ),
            ),
          ),
        ),
      );

      await container
          .read(openHeadunitProvider.notifier)
          .refreshStatus(queryLiveState: false);
      container.read(openHeadunitProvider.notifier).ingestNavigationMap(
        <String, dynamic>{
          'distance_meters': 220,
          'time_seconds': 24,
          'road': 'Av. Lazaro Cardenas',
          'current_road': 'Periferico Sur',
          'action_text': '2da salida',
          'turn_side': 2,
          'next_event_type': 13,
          'turn_number': 2,
          'turn_angle': 135,
          'total_distance_meters': 4800,
          'total_time_seconds': 480,
          'receivedAtMs': 5000,
        },
      );
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('24 S'), findsOneWidget);
      expect(find.textContaining('PERIFERICO SUR'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('ohu_voice_assist_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('ohu_call_answer_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('ohu_call_end_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      disposed = true;
      container.dispose();
    });

    testWidgets(
        'AaCallOverlayBanner muestra llamada entrante en RS Modern y R.S. Monitor, contesta y cuelga',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const channel = MethodChannel('com.rs.digital.cockpit/open_headunit');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final aaKeys = <String>[];

      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        if (call.method == 'getStatus') {
          return <String, dynamic>{
            'installed': true,
            'versionName': '4.3.0-beta1',
            'zlinkDetected': false,
            'session': <String, dynamic>{},
            'navigation': <String, dynamic>{},
            'call': <String, dynamic>{},
          };
        }
        if (call.method == 'sendAaKey') {
          aaKeys
              .add((call.arguments as Map<dynamic, dynamic>)['key'] as String);
          return true;
        }
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      for (final isRetro in <bool>[false, true]) {
        aaKeys.clear();
        final theme =
            isRetro ? AppTheme.rsMonitorTheme : AppTheme.nightStageTheme;
        final container = ProviderContainer();
        var disposed = false;
        addTearDown(() {
          if (!disposed) container.dispose();
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(10),
                  child: Column(
                    children: [
                      AaCallOverlayBanner(),
                      Expanded(child: SizedBox()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        container.read(openHeadunitProvider.notifier).ingestCallMap(
          <String, dynamic>{
            'active': true,
            'ringing': true,
            'caller': 'Carlos RS',
            'statusText': 'Llamada entrante',
            'sourcePackage': 'com.google.android.dialer',
            'receivedAtMs': 5000,
          },
        );
        await tester.pump(const Duration(milliseconds: 120));

        expect(
          find.byKey(const ValueKey<String>('aa_call_overlay_banner')),
          findsOneWidget,
        );
        expect(
          find.text(isRetro ? 'CARLOS RS' : 'Carlos RS'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey<String>('aa_call_banner_answer')),
        );
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tap(
          find.byKey(const ValueKey<String>('aa_call_banner_end')),
        );
        await tester.pump(const Duration(milliseconds: 80));

        expect(aaKeys, equals(<String>['call_answer', 'call_end']));

        await tester.pumpWidget(const SizedBox.shrink());
        disposed = true;
        container.dispose();
      }
    });
  });

  group(
      '11. Correcciones v2.17.1 (Blackbox silencioso, Odómetro OBD2, USB OBD2 y Táctil)',
      () {
    test(
        'TelemetrySessionStatsNotifier.recordFrame alimenta odometro OBD2 incluso con SpeedSourceMode.gps',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container
          .read(appSettingsProvider.notifier)
          .setSpeedSourceMode(SpeedSourceMode.gps);
      final fcm = container.read(fcmTopicsProvider.notifier);
      await fcm.updateVehicleOdometerKm(120000.0);

      final statsNotifier =
          container.read(telemetrySessionStatsProvider.notifier);
      final t0 = DateTime(2026, 12, 31, 10, 0, 0);
      statsNotifier.recordFrame(
        ObdTelemetryFrame.initial(isSimulator: false).copyWith(
          rpm: 2800,
          speedKmh: 72,
          timestamp: t0,
        ),
      );
      statsNotifier.recordFrame(
        ObdTelemetryFrame.initial(isSimulator: false).copyWith(
          rpm: 2850,
          speedKmh: 72,
          timestamp: t0.add(const Duration(seconds: 2)),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final updatedOdo = container.read(fcmTopicsProvider);
      expect(updatedOdo.vehicleOdometerKm, greaterThan(120000.03));
      expect(updatedOdo.odometerSource, equals(OdometerSource.obdSpeed));
    });

    test(
        'Auto-guardado Blackbox al apagar ECU guarda resumen sin disparar notificacion de sistema',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_obd_auto_connect': false,
        'rs_ecu_bt_enabled': true,
        'rs_blackbox_auto_save': true,
      });

      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var ecuAlive = true;

      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'listDevices') {
          return <dynamic>[
            <String, dynamic>{
              'deviceId': 1002,
              'deviceName': '/dev/bus/usb/001/002',
              'productName': 'vLinker FS USB',
              'vendorId': 0x0403,
              'productId': 0x6015,
              'driverName': 'FTDI',
              'hasPermission': true,
            },
          ];
        }
        if (call.method == 'connect') {
          return <String, dynamic>{
            'connected': true,
            'deviceId': 1002,
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'upgradeStnBaudRate') {
          return <String, dynamic>{'upgraded': false, 'baudRate': 115200};
        }
        if (call.method == 'sendCommand') {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final cmd = (((call.arguments as Map<dynamic, dynamic>?)?['command']
                      as String?) ??
                  '')
              .trim()
              .toUpperCase();
          if (cmd == 'ATZ') return 'ELM327 v2.2';
          if (cmd == 'STI') return '?';
          if (cmd == 'ATRV') return '13.8V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (!ecuAlive && !cmd.startsWith('AT')) {
            return 'UNABLE TO CONNECT';
          }
          if (cmd == '010C' || cmd == '010C1') return '41 0C 19 00'; // 1600 RPM
          if (cmd == '0105' || cmd == '01051') return '41 05 82';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(usbChannel, null));

      final spyFcm = _SpyFcmTopicsNotifier();
      final container = ProviderContainer(
        overrides: [
          fcmTopicsProvider.overrideWith(() => spyFcm),
        ],
      );
      addTearDown(container.dispose);

      container.read(blackboxRealtimeProvider);
      final statsNotifier =
          container.read(telemetrySessionStatsProvider.notifier);
      final t0 = DateTime(2026, 12, 31, 11, 0, 0);
      for (var i = 0; i < 16; i++) {
        statsNotifier.recordFrame(
          ObdTelemetryFrame.initial(isSimulator: false).copyWith(
            rpm: 3100,
            speedKmh: 65,
            coolantTempC: 89,
            timestamp: t0.add(Duration(milliseconds: i * 100)),
          ),
        );
      }

      final obdNotifier = container.read(obdConnectionModeProvider.notifier);
      await obdNotifier.connectToUsbAdapter(
        deviceId: 1002,
        deviceName: 'vLinker FS USB',
      );
      expect(
        container.read(obdConnectionModeProvider).linkStatus,
        equals(ObdLinkStatus.connectedEcuReady),
      );

      ecuAlive = false;
      for (var i = 0; i < 16; i++) {
        if (container.read(obdConnectionModeProvider).lastAutoSaveSummary !=
            null) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      expect(
        container.read(obdConnectionModeProvider).lastAutoSaveSummary,
        isNotNull,
      );
      expect(container.read(blackboxRealtimeProvider), isNotEmpty);
      expect(spyFcm.notificationTitles, isEmpty);
      await obdNotifier.cancelConnecting();
    });

    test(
        'ObdConnectionModeNotifier ignora eventos USB ajenos, refresca deviceId tras re-enumeracion y reescanea en onAppResumed',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_obd_auto_connect': false,
        'rs_ecu_bt_enabled': true,
        'rs_obd_transport_type': 'usb',
      });

      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      const rfcommChannel = MethodChannel('com.renaultsport.clio172/rfcomm');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      var listedDeviceId = 1002;
      var connectCount = 0;
      int? lastConnectedDeviceId;

      messenger.setMockMethodCallHandler(rfcommChannel,
          (MethodCall call) async {
        if (call.method == 'getPairedDevices') return <dynamic>[];
        if (call.method == 'disconnect') return true;
        return null;
      });
      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'listDevices') {
          return <dynamic>[
            <String, dynamic>{
              'deviceId': listedDeviceId,
              'deviceName': '/dev/bus/usb/001/00$listedDeviceId',
              'productName': 'vLinker FS USB',
              'vendorId': 0x0403,
              'productId': 0x6015,
              'driverName': 'FTDI',
              'hasPermission': true,
            },
          ];
        }
        if (call.method == 'connect') {
          connectCount++;
          lastConnectedDeviceId =
              ((call.arguments as Map<dynamic, dynamic>?)?['deviceId'] as num?)
                  ?.toInt();
          return <String, dynamic>{
            'connected': true,
            'deviceId': lastConnectedDeviceId ?? listedDeviceId,
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'upgradeStnBaudRate') {
          return <String, dynamic>{'upgraded': false, 'baudRate': 115200};
        }
        if (call.method == 'sendCommand') {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final cmd = (((call.arguments as Map<dynamic, dynamic>?)?['command']
                      as String?) ??
                  '')
              .trim()
              .toUpperCase();
          if (cmd == 'ATZ') return 'ELM327 v2.2';
          if (cmd == 'STI') return '?';
          if (cmd == 'ATRV') return '13.9V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (cmd == '010C' || cmd == '010C1') return '41 0C 0D AC';
          if (cmd == '0105' || cmd == '01051') return '41 05 82';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(usbChannel, null);
        messenger.setMockMethodCallHandler(rfcommChannel, null);
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(obdConnectionModeProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(
        container.read(obdConnectionModeProvider).transportType,
        equals(ObdTransportType.usb),
      );
      expect(
        container.read(obdConnectionModeProvider).isConnected,
        isFalse,
      );
      expect(
        container.read(obdConnectionModeProvider).selectedUsbDeviceId,
        equals(1002),
      );
      await notifier.setAutoConnectEnabled(true);

      // Evento attached de un dispositivo no-OBD (p.ej. smartphone CDC/ACM con ID 9999)
      connectCount = 0;
      await messenger.handlePlatformMessage(
        'com.renaultsport.clio172/obd_usb',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onUsbDevicesChanged', <String, dynamic>{
            'event': 'attached',
            'deviceId': 9999,
          }),
        ),
        (_) {},
      );
      expect(connectCount, equals(0));
      expect(
        container.read(obdConnectionModeProvider).selectedUsbDeviceId,
        equals(1002),
      );

      // Tras re-enumeracion del hub USB cambia deviceId 1002 -> 2002; onAppResumed debe re-escanear y reconectar al nuevo ID
      listedDeviceId = 2002;
      await notifier.onAppResumed();
      expect(connectCount, equals(1));
      expect(lastConnectedDeviceId, equals(2002));
      expect(
        container.read(obdConnectionModeProvider).selectedUsbDeviceId,
        equals(2002),
      );
      await notifier.cancelConnecting();
    });

    test(
        'TactileSoundNotifier limita rafagas rapidas con cooldown de 55 ms y preview lo omite',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const launcherChannel =
          MethodChannel('com.renaultsport.clio172/launcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <Map<String, dynamic>>[];

      messenger.setMockMethodCallHandler(launcherChannel,
          (MethodCall call) async {
        if (call.method == 'playButtonSound') {
          calls.add(
            Map<String, dynamic>.from(call.arguments as Map<dynamic, dynamic>),
          );
          return true;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(launcherChannel, null),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(tactileSoundProvider.notifier);
      await notifier.setSound(TactileButtonSound.lcd);
      calls.clear();

      for (var i = 0; i < 6; i++) {
        await notifier.playTap();
      }
      expect(calls.length, equals(1));
      expect(calls.single['bypassCooldown'], isFalse);

      await notifier.preview(TactileButtonSound.chime, 45);
      expect(calls.length, equals(2));
      expect(calls.last['soundId'], equals('chime'));
      expect(calls.last['bypassCooldown'], isTrue);
    });
  });

  group(
      '12. Recuperación automática OBD2 v2.17.2 (ECU Waiting, ATZ y Watcher USB)',
      () {
    test(
        'RealElm327BluetoothDataSource recupera automaticamente de adapterConnectedEcuWaiting a connectedEcuReady usando ATPC/ATSP5 con timeout completo (>=4000ms)',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      var ecuAlive = false;
      final recorded = <({String cmd, int timeoutMs})>[];
      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'connect') {
          return <String, dynamic>{
            'connected': true,
            'deviceId': 1002,
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'sendCommand') {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final args = call.arguments as Map<dynamic, dynamic>?;
          final cmd =
              ((args?['command'] as String?) ?? '').trim().toUpperCase();
          final timeoutMs = (args?['timeoutMs'] as num?)?.toInt() ?? 0;
          recorded.add((cmd: cmd, timeoutMs: timeoutMs));
          if (cmd == 'ATZ') return 'ELM327 v2.2';
          if (cmd == 'STI') return '?';
          if (cmd == 'ATRV') return '12.6V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (!ecuAlive && cmd == '010C') return 'UNABLE TO CONNECT';
          if (ecuAlive && (cmd == '010C' || cmd == '010C1')) {
            return '41 0C 19 00'; // 1600 RPM
          }
          if (cmd == '0105' || cmd == '01051') return '41 05 82';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(usbChannel, null));

      final ds = RealElm327BluetoothDataSource();
      await ds.connectUsb(deviceId: 1002, deviceLabel: 'vLinker FS USB');
      expect(
        ds.currentLinkStatus,
        equals(ObdLinkStatus.adapterConnectedEcuWaiting),
      );

      recorded.clear();
      ecuAlive = true;
      for (var i = 0; i < 45; i++) {
        if (ds.currentLinkStatus == ObdLinkStatus.connectedEcuReady) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      expect(ds.currentLinkStatus, equals(ObdLinkStatus.connectedEcuReady));
      expect(ds.currentFrame.rpm, closeTo(1600.0, 0.1));
      expect(recorded.any((r) => r.cmd == 'ATPC'), isTrue);
      expect(recorded.any((r) => r.cmd == 'ATSP5'), isTrue);
      expect(
        recorded.any((r) => r.cmd == '010C' && r.timeoutMs >= 4000),
        isTrue,
      );
      await ds.disconnect();
    });

    test(
        'RealElm327BluetoothDataSource reintenta ATZ cuando el adaptador USB despierta de reposo',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      var atzCount = 0;
      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'connect') {
          return <String, dynamic>{
            'connected': true,
            'deviceId': 1002,
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'sendCommand') {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final cmd = (((call.arguments as Map<dynamic, dynamic>?)?['command']
                      as String?) ??
                  '')
              .trim()
              .toUpperCase();
          if (cmd == 'ATZ') {
            atzCount++;
            return atzCount == 1 ? 'TIMEOUT' : 'ELM327 v2.2';
          }
          if (cmd == 'STI') return '?';
          if (cmd == 'ATRV') return '12.8V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (cmd == '010C' || cmd == '010C1') return '41 0C 0D AC';
          if (cmd == '0105' || cmd == '01051') return '41 05 82';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(usbChannel, null));

      final ds = RealElm327BluetoothDataSource();
      await ds.connectUsb(deviceId: 1002, deviceLabel: 'vLinker FS USB');

      expect(atzCount, equals(2));
      expect(ds.currentLinkStatus, equals(ObdLinkStatus.connectedEcuReady));
      await ds.disconnect();
    });

    test(
        'ObdConnectionModeNotifier detecta USB tardio tras arranque mediante watcher automatico, reintenta en onAppResumed desde reconnecting y no hace spam tras USB_PERM_DENIED',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final prevInterval = ObdConnectionModeNotifier.usbWatchInterval;
      ObdConnectionModeNotifier.usbWatchInterval =
          const Duration(milliseconds: 40);
      addTearDown(() {
        ObdConnectionModeNotifier.usbWatchInterval = prevInterval;
      });

      SharedPreferences.setMockInitialValues(<String, Object>{
        'rs_obd_auto_connect': true,
        'rs_ecu_bt_enabled': true,
        'rs_obd_transport_type': 'usb',
      });

      const usbChannel = MethodChannel('com.renaultsport.clio172/obd_usb');
      const rfcommChannel = MethodChannel('com.renaultsport.clio172/rfcomm');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      var usbPresent = false;
      var denyPerm = false;
      var connectCount = 0;

      messenger.setMockMethodCallHandler(rfcommChannel,
          (MethodCall call) async {
        if (call.method == 'getPairedDevices') return <dynamic>[];
        if (call.method == 'disconnect') return true;
        return null;
      });
      messenger.setMockMethodCallHandler(usbChannel, (MethodCall call) async {
        if (call.method == 'listDevices') {
          if (!usbPresent) return <dynamic>[];
          return <dynamic>[
            <String, dynamic>{
              'deviceId': 1002,
              'deviceName': '/dev/bus/usb/001/002',
              'productName': 'vLinker FS USB',
              'vendorId': 0x0403,
              'productId': 0x6015,
              'driverName': 'FTDI',
              'hasPermission': !denyPerm,
            },
          ];
        }
        if (call.method == 'connect') {
          connectCount++;
          if (denyPerm) {
            throw PlatformException(
              code: 'USB_PERM_DENIED',
              message: 'Permiso USB denegado',
            );
          }
          return <String, dynamic>{
            'connected': true,
            'deviceId': 1002,
            'productName': 'vLinker FS USB',
            'driverName': 'FTDI',
            'baudRate': 115200,
          };
        }
        if (call.method == 'upgradeStnBaudRate') {
          return <String, dynamic>{'upgraded': false, 'baudRate': 115200};
        }
        if (call.method == 'sendCommand') {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final cmd = (((call.arguments as Map<dynamic, dynamic>?)?['command']
                      as String?) ??
                  '')
              .trim()
              .toUpperCase();
          if (cmd == 'ATZ') return 'ELM327 v2.2';
          if (cmd == 'STI') return '?';
          if (cmd == 'ATRV') return '13.9V';
          if (cmd == 'ATDP') return 'ISO 14230-4 KWP';
          if (cmd == '010C' || cmd == '010C1') return '41 0C 0D AC';
          if (cmd == '0105' || cmd == '01051') return '41 05 82';
          return 'OK';
        }
        if (call.method == 'disconnect') return true;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(usbChannel, null);
        messenger.setMockMethodCallHandler(rfcommChannel, null);
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(obdConnectionModeProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(
        container.read(obdConnectionModeProvider).transportType,
        equals(ObdTransportType.usb),
      );
      expect(container.read(obdConnectionModeProvider).isConnected, isFalse);
      expect(connectCount, equals(0));

      // El hub USB enumera el escáner después del arranque sin broadcast ATTACHED
      usbPresent = true;
      for (var i = 0; i < 40; i++) {
        if (container.read(obdConnectionModeProvider).isConnected) break;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(connectCount, equals(1));
      expect(container.read(obdConnectionModeProvider).isConnected, isTrue);

      // USB_PERM_DENIED detiene el watcher para evitar spam de diálogos
      denyPerm = true;
      connectCount = 0;
      await notifier.connectToUsbAdapter(
        deviceId: 1002,
        deviceName: 'vLinker FS USB',
      );
      expect(connectCount, equals(1));
      expect(
        container.read(obdConnectionModeProvider).linkStatus,
        equals(ObdLinkStatus.disconnected),
      );
      await Future<void>.delayed(const Duration(milliseconds: 160));
      expect(connectCount, equals(1));

      // Al volver al frente (onAppResumed), limpia el bloqueo de permiso y reconecta
      denyPerm = false;
      await notifier.onAppResumed();
      expect(connectCount, equals(2));
      expect(
        container.read(obdConnectionModeProvider).linkStatus,
        equals(ObdLinkStatus.connectedEcuReady),
      );
      await notifier.cancelConnecting();
    });

    test(
        'MultimediaHubNotifier preserva identidad de Uint8List cuando artworkUnchanged es true y limpia al cambiar pista',
        () {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(multimediaHubProvider.notifier);
      final initialBytes = Uint8List.fromList(<int>[1, 2, 3, 4, 5]);
      notifier.applyMediaSessionMapForTest(<String, dynamic>{
        'hasPermission': true,
        'hasActiveSession': true,
        'title': 'Track A',
        'artist': 'Artist A',
        'album': 'Album A',
        'artworkKey': 'pkg|Track A|Artist A|Album A|',
        'artworkUnchanged': false,
        'albumArtBytes': initialBytes,
      });

      final afterFirst = container.read(multimediaHubProvider);
      expect(identical(afterFirst.albumArtBytes, initialBytes), isTrue);
      expect(afterFirst.artworkKey, equals('pkg|Track A|Artist A|Album A|'));

      notifier.applyMediaSessionMapForTest(<String, dynamic>{
        'hasPermission': true,
        'hasActiveSession': true,
        'title': 'Track A',
        'artist': 'Artist A',
        'album': 'Album A',
        'positionMs': 4000,
        'artworkKey': 'pkg|Track A|Artist A|Album A|',
        'artworkUnchanged': true,
        'albumArtBytes': null,
      });

      final afterDelta = container.read(multimediaHubProvider);
      expect(identical(afterDelta.albumArtBytes, initialBytes), isTrue);
      expect(afterDelta.positionMs, equals(4000));

      notifier.applyMediaSessionMapForTest(<String, dynamic>{
        'hasPermission': true,
        'hasActiveSession': true,
        'title': 'Track B',
        'artist': 'Artist B',
        'album': 'Album B',
        'artworkKey': 'pkg|Track B|Artist B|Album B|',
        'artworkUnchanged': false,
        'albumArtBytes': null,
      });

      final afterChange = container.read(multimediaHubProvider);
      expect(afterChange.albumArtBytes, isNull);
      expect(afterChange.artworkKey, equals('pkg|Track B|Artist B|Album B|'));
    });

    test(
        'CabinLauncherNotifier.pruneNonEssentialInstalledApps conserva favoritos, recientes y DSP y permite recargar',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      var loadCalls = 0;
      const launcherChannel =
          MethodChannel('com.renaultsport.clio172/launcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(launcherChannel, (call) async {
        if (call.method == 'getInstalledLaunchableApps') {
          loadCalls++;
          return <Map<String, dynamic>>[
            <String, dynamic>{
              'packageName': 'com.fav.app',
              'activityName': 'Main',
              'label': 'Fav App',
              'iconBytes': Uint8List.fromList(<int>[1, 2, 3]),
            },
            <String, dynamic>{
              'packageName': 'com.recent.app',
              'activityName': 'Main',
              'label': 'Recent App',
              'iconBytes': Uint8List.fromList(<int>[4, 5, 6]),
            },
            <String, dynamic>{
              'packageName': 'com.dsp.eq',
              'activityName': 'EqActivity',
              'label': 'DSP EQ',
              'iconBytes': Uint8List.fromList(<int>[7, 8, 9]),
            },
            <String, dynamic>{
              'packageName': 'com.unused.app',
              'activityName': 'Main',
              'label': 'Unused App',
              'iconBytes': Uint8List.fromList(<int>[10, 11, 12]),
            },
          ];
        }
        return null;
      });
      addTearDown(
          () => messenger.setMockMethodCallHandler(launcherChannel, null));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container
          .read(appSettingsProvider.notifier)
          .setMultimediaDspShortcutApp(
            packageName: 'com.dsp.eq',
            activityName: 'EqActivity',
            appLabel: 'DSP EQ',
          );
      final launcher = container.read(cabinLauncherProvider.notifier);
      await launcher.toggleFavorite('com.fav.app/Main');
      await launcher.recordRecentLaunch('com.recent.app/Main');
      await launcher.loadInstalledApps();

      expect(loadCalls, equals(1));
      expect(container.read(cabinLauncherProvider).installedApps.length, 4);
      expect(
        container.read(cabinLauncherProvider).hasFullInstalledAppsCatalog,
        isTrue,
      );

      launcher.pruneNonEssentialInstalledApps();
      final pruned = container.read(cabinLauncherProvider);
      expect(pruned.hasFullInstalledAppsCatalog, isFalse);
      expect(
        pruned.installedApps.map((a) => a.packageName).toSet(),
        equals(<String>{'com.fav.app', 'com.recent.app', 'com.dsp.eq'}),
      );

      await launcher.loadInstalledApps();
      expect(loadCalls, equals(2));
      expect(container.read(cabinLauncherProvider).installedApps.length, 4);
      expect(
        container.read(cabinLauncherProvider).hasFullInstalledAppsCatalog,
        isTrue,
      );
    });

    test('TrackMapTelemetryNotifier.detachFullTrackMapController es seguro',
        () {
      final container = ProviderContainer(
        overrides: [
          trackMapTelemetryProvider.overrideWith(_TestTrackMapNotifier.new),
        ],
      );
      addTearDown(container.dispose);
      expect(
        () => container
            .read(trackMapTelemetryProvider.notifier)
            .detachFullTrackMapController(),
        returnsNormally,
      );
    });

    test(
        'parseRealtimeSpectrumEvent parsea Float64List y List<num>, acota rangos y rechaza datos invalidos',
        () {
      final payload = Float64List(21);
      for (var i = 0; i < 20; i++) {
        payload[i] = i == 0 ? -0.5 : (i == 19 ? 1.8 : i / 20.0);
      }
      payload[20] = 1.0;

      final frame = parseRealtimeSpectrumEvent(payload);
      expect(frame, isNotNull);
      expect(frame!.bands.length, equals(20));
      expect(frame.bands.first, equals(0.0));
      expect(frame.bands.last, equals(1.0));
      expect(frame.hasLiveSignal, isTrue);

      final silent = List<num>.filled(21, 0.0);
      final silentFrame = parseRealtimeSpectrumEvent(silent);
      expect(silentFrame, isNotNull);
      expect(silentFrame!.hasLiveSignal, isFalse);

      expect(parseRealtimeSpectrumEvent(const <double>[0.1, 0.2]), isNull);
      expect(parseRealtimeSpectrumEvent('invalid'), isNull);
      final bad = List<dynamic>.filled(20, 0.5);
      bad[5] = double.nan;
      expect(parseRealtimeSpectrumEvent(bad), isNull);
    });

    testWidgets(
        'MultimediaSpectrumWidget en R.S. Monitor procesa FFT en tiempo real y hace fallback ante silencio',
        (WidgetTester tester) async {
      final controller = StreamController<dynamic>.broadcast();
      addTearDown(controller.close);
      const retro = RsRetroPalette.rsMonitor;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: MultimediaSpectrumWidget(
                  isActive: true,
                  volumePercent: 0.8,
                  isAttenuated: false,
                  trackSeed: 7,
                  reduceGpuEffects: true,
                  cap30Fps: true,
                  realtimeEnabled: true,
                  realtimeStreamOverride: controller.stream,
                  primaryColor: retro.ink,
                  inkColor: retro.ink,
                  retro: retro,
                  isDark: true,
                  height: 44,
                ),
              ),
            ),
          ),
        ),
      );

      final liveFrame = Float64List(21);
      for (var i = 0; i < 20; i++) {
        liveFrame[i] = 0.75;
      }
      liveFrame[20] = 1.0;
      controller.add(liveFrame);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.takeException(), isNull);

      final silentFrame = Float64List(21);
      controller.add(silentFrame);
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'MultimediaSpectrumWidget mantiene vivo el EventChannel al cambiar de tema y libera al desmontar',
        (WidgetTester tester) async {
      resetSharedAudioSpectrumBusForTest();
      const channelName = 'com.renaultsport.clio172/audio_spectrum';
      const codec = StandardMethodCodec();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var listenCount = 0;
      var cancelCount = 0;

      messenger.setMockMethodCallHandler(
        const MethodChannel(channelName),
        (MethodCall call) async {
          if (call.method == 'listen') {
            listenCount++;
          } else if (call.method == 'cancel') {
            cancelCount++;
          }
          return null;
        },
      );
      addTearDown(() {
        resetSharedAudioSpectrumBusForTest();
        messenger.setMockMethodCallHandler(
          const MethodChannel(channelName),
          null,
        );
      });

      // 1. Montar en RS Modern
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: MultimediaSpectrumWidget(
                  key: ValueKey<String>('spec_modern'),
                  isActive: true,
                  volumePercent: 0.8,
                  isAttenuated: false,
                  trackSeed: 11,
                  reduceGpuEffects: false,
                  cap30Fps: false,
                  realtimeEnabled: true,
                  primaryColor: Colors.orange,
                  inkColor: Colors.white,
                  retro: null,
                  isDark: true,
                  height: 44,
                ),
              ),
            ),
          ),
        ),
      );
      expect(listenCount, equals(1));
      expect(cancelCount, equals(0));

      // Inyectar trama FFT viva por el EventChannel simulado
      final livePayload = Float64List(21);
      for (var i = 0; i < 20; i++) {
        livePayload[i] = 0.55;
      }
      livePayload[20] = 1.0;
      await messenger.handlePlatformMessage(
        channelName,
        codec.encodeSuccessEnvelope(livePayload),
        (_) {},
      );
      await tester.pump(const Duration(milliseconds: 20));

      // 2. Cambiar a R.S. Monitor con distinta key (simula swap de tema/workspace)
      const retro = RsRetroPalette.rsMonitor;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: MultimediaSpectrumWidget(
                  key: const ValueKey<String>('spec_retro'),
                  isActive: true,
                  volumePercent: 0.8,
                  isAttenuated: false,
                  trackSeed: 11,
                  reduceGpuEffects: true,
                  cap30Fps: true,
                  realtimeEnabled: true,
                  primaryColor: retro.ink,
                  inkColor: retro.ink,
                  retro: retro,
                  isDark: true,
                  height: 44,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 20));
      expect(listenCount, equals(1));
      expect(cancelCount, equals(0));

      // 3. Desmontar completamente y esperar debounce de liberación (200 ms)
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump(const Duration(milliseconds: 250));
      expect(cancelCount, equals(1));
      expect(tester.takeException(), isNull);
    });
  });
}

class _SpyFcmTopicsNotifier extends FcmTopicsNotifier {
  final List<String> notificationTitles = <String>[];

  @override
  Future<void> triggerSystemNotification({
    required String title,
    required String body,
    required String topic,
  }) async {
    notificationTitles.add(title);
  }
}

class _TestMultimediaTabNotifier extends CockpitTabNotifier {
  @override
  CockpitSectionTab build() => CockpitSectionTab.multimediaHub;
}
