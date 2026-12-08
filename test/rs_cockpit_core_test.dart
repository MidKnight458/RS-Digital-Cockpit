import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/core/l10n/app_l10n.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/core/launcher/car_launcher_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/auth_profile/models/pilot_profile.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/cockpit_dashboard/widgets/launcher_dock_widget.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/settings/models/app_settings_models.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/settings/providers/app_settings_provider.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/telemetry/models/obd_telemetry_frame.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/telemetry/services/cabin_audio_alert_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/telemetry/services/elm327_service.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/vehicle_garage/models/vehicle_garage_models.dart';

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
        equals(SettingsCategory.displayPerformance),
      );

      // Re-tocar Ajustes en el dock mantiene o restaura la pantalla principal de Ajustes.
      tabNotifier.selectTab(CockpitSectionTab.settingsHub);
      expect(container.read(settingsMobileDetailOpenProvider), isFalse);
      expect(
        container.read(selectedSettingsCategoryProvider),
        equals(SettingsCategory.displayPerformance),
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
}
