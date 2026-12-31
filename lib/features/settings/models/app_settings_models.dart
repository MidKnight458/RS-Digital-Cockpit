import 'package:flutter/material.dart';
import '../../../core/l10n/app_l10n.dart';

/// Estrategia de control de volumen multimedia según el dispositivo.
enum VolumeControlMode {
  auto(
    'auto',
    'Automático (Recomendado)',
    'Detecta si es teléfono/tablet o pantalla automotriz y elige la estrategia ideal.',
  ),
  standard(
    'standard',
    'Estándar Android (Silencioso)',
    'Ajuste directo sobre AudioManager sin mostrar popup del sistema.',
  ),
  headunitHybrid(
    'headunit_hybrid',
    'Pantalla Automotriz (MCU / Híbrido)',
    'Combina MediaController, AudioManager con UI, CarAudio y eventos físicos MCU/SWC.',
  ),
  systemOverlay(
    'system_overlay',
    'Panel del Sistema (Overlay nativo)',
    'Invoca el deslizador nativo del sistema Android/MCU para cambiar el volumen maestro.',
  );

  final String channelValue;
  final String label;
  final String description;

  const VolumeControlMode(
    this.channelValue,
    this.label,
    this.description,
  );

  String localizedLabel(AppL10n l10n) => switch (this) {
        VolumeControlMode.auto =>
          l10n.pick('Automático (Recomendado)', 'Automatic (Recommended)'),
        VolumeControlMode.standard => l10n.pick(
            'Estándar Android (Silencioso)', 'Standard Android (Silent)'),
        VolumeControlMode.headunitHybrid => l10n.pick(
            'Pantalla Automotriz (MCU / Híbrido)',
            'Car Head Unit (MCU / Hybrid)',
          ),
        VolumeControlMode.systemOverlay => l10n.pick(
            'Panel del Sistema (Overlay nativo)',
            'System Panel (Native Overlay)',
          ),
      };

  String localizedDescription(AppL10n l10n) => switch (this) {
        VolumeControlMode.auto => l10n.pick(
            'Detecta si es teléfono/tablet o pantalla automotriz y elige la estrategia ideal.',
            'Detects phone/tablet vs. car head unit and selects the best control method.',
          ),
        VolumeControlMode.standard => l10n.pick(
            'Ajuste directo sobre AudioManager sin mostrar popup del sistema.',
            'Direct AudioManager volume control without showing the system popup.',
          ),
        VolumeControlMode.headunitHybrid => l10n.pick(
            'Combina MediaController, AudioManager con UI, CarAudio y eventos físicos MCU/SWC.',
            'Combines MediaController, AudioManager UI, CarAudio, and hardware MCU/SWC keys.',
          ),
        VolumeControlMode.systemOverlay => l10n.pick(
            'Invoca el deslizador nativo del sistema Android/MCU para cambiar el volumen maestro.',
            'Opens the native Android/MCU slider to adjust master amplifier volume.',
          ),
      };

  static VolumeControlMode fromChannelValue(String? raw) {
    return VolumeControlMode.values.firstWhere(
      (mode) => mode.channelValue == raw,
      orElse: () => VolumeControlMode.auto,
    );
  }
}

/// Comportamiento de bloqueo de apagado automático de pantalla.
enum KeepScreenOnMode {
  cockpitMediaEcu(
    'cockpit_media_ecu',
    'En Cockpit, Multimedia y ECU',
    'Mantiene la pantalla encendida al conducir o diagnosticar y permite reposo en ajustes.',
  ),
  always(
    'always',
    'Siempre encendida en la app',
    'Ideal para pantallas fijas en consola o uso continuo como Car Launcher.',
  ),
  systemDefault(
    'system_default',
    'Seguir tiempo de espera de Android',
    'Deja que Android apague la pantalla según el temporizador del sistema.',
  );

  final String id;
  final String label;
  final String description;

  const KeepScreenOnMode(this.id, this.label, this.description);

  String localizedLabel(AppL10n l10n) => switch (this) {
        KeepScreenOnMode.cockpitMediaEcu => l10n.pick(
            'En Cockpit, Multimedia y ECU',
            'In Cockpit, Multimedia & ECU',
          ),
        KeepScreenOnMode.always => l10n.pick(
            'Siempre encendida en la app',
            'Always on inside app',
          ),
        KeepScreenOnMode.systemDefault => l10n.pick(
            'Seguir tiempo de espera de Android',
            'Follow Android screen timeout',
          ),
      };

  String localizedDescription(AppL10n l10n) => switch (this) {
        KeepScreenOnMode.cockpitMediaEcu => l10n.pick(
            'Mantiene la pantalla encendida al conducir o diagnosticar y permite reposo en ajustes.',
            'Keeps screen awake while driving or diagnosing and allows sleep in settings.',
          ),
        KeepScreenOnMode.always => l10n.pick(
            'Ideal para pantallas fijas en consola o uso continuo como Car Launcher.',
            'Ideal for dashboard head units or continuous Car Launcher use.',
          ),
        KeepScreenOnMode.systemDefault => l10n.pick(
            'Deja que Android apague la pantalla según el temporizador del sistema.',
            'Lets Android turn off the screen using the system timeout.',
          ),
      };

  static KeepScreenOnMode fromId(String? raw) {
    return KeepScreenOnMode.values.firstWhere(
      (m) => m.id == raw,
      orElse: () => KeepScreenOnMode.cockpitMediaEcu,
    );
  }
}

/// Tarjetas modulares disponibles para la columna lateral (o inferior en vertical) del Cockpit.
enum CockpitCardType {
  gForce(
    'g_force',
    'Monitor Fuerzas G',
    'Vector inercial lateral/longitudinal en tiempo real (requiere sensor IMU o simulador).',
    Icons.track_changes_rounded,
    requiresImu: true,
  ),
  miniMap(
    'mini_map',
    'Mini Mapa GPS',
    'Vista de navegación en vivo centrada en el vehículo.',
    Icons.map_rounded,
  ),
  turnByTurn(
    'turn_by_turn',
    'Navegación Turn-by-Turn',
    'Flechas animadas, metros y próxima maniobra en vivo desde Android Auto (Open Headunit).',
    Icons.turn_right_rounded,
  ),
  mediaControl(
    'media_control',
    'Control Multimedia',
    'Carátula, pista activa, transporte y volumen rápido directo en el Cockpit.',
    Icons.music_note_rounded,
  ),
  obdLiveMetrics(
    'obd_live_metrics',
    'Telemetría Motor F4R',
    'Refrigerante, batería, mariposa TPS, MAP, avance de encendido y velocidad.',
    Icons.sensors_rounded,
  ),
  tripSession(
    'trip_session',
    'Viaje, Reloj y Picos',
    'Hora actual, distancia del viaje, Peak RPM, velocidad máxima y mejor 0-100 km/h.',
    Icons.timer_rounded,
  ),
  quickApps(
    'quick_apps',
    'Apps Rápidas de Cabina',
    'Accesos táctiles directos a tus aplicaciones favoritas instaladas.',
    Icons.apps_rounded,
  ),
  none(
    'none',
    'Ocultar panel',
    'Libera este espacio para dar más protagonismo al tacómetro principal.',
    Icons.visibility_off_rounded,
  );

  final String id;
  final String label;
  final String shortDescription;
  final IconData icon;
  final bool requiresImu;

  const CockpitCardType(
    this.id,
    this.label,
    this.shortDescription,
    this.icon, {
    this.requiresImu = false,
  });

  String localizedLabel(AppL10n l10n) => switch (this) {
        CockpitCardType.gForce =>
          l10n.pick('Monitor Fuerzas G', 'G-Force Monitor'),
        CockpitCardType.miniMap => l10n.pick('Mini Mapa GPS', 'GPS Mini Map'),
        CockpitCardType.turnByTurn =>
          l10n.pick('Navegación Turn-by-Turn', 'Turn-by-Turn Nav'),
        CockpitCardType.mediaControl =>
          l10n.pick('Control Multimedia', 'Media Control'),
        CockpitCardType.obdLiveMetrics =>
          l10n.pick('Telemetría Motor', 'Engine Telemetry'),
        CockpitCardType.tripSession =>
          l10n.pick('Viaje, Reloj y Picos', 'Trip, Clock & Peaks'),
        CockpitCardType.quickApps =>
          l10n.pick('Apps Rápidas de Cabina', 'Quick Cabin Apps'),
        CockpitCardType.none => l10n.pick('Ocultar panel', 'Hide panel'),
      };

  String localizedDescription(AppL10n l10n) => switch (this) {
        CockpitCardType.gForce => l10n.pick(
            'Vector inercial lateral/longitudinal en tiempo real (requiere sensor IMU o simulador).',
            'Real-time lateral/longitudinal G vector (requires IMU sensor or simulator).',
          ),
        CockpitCardType.miniMap => l10n.pick(
            'Vista de navegación en vivo centrada en el vehículo.',
            'Live navigation view centered on your vehicle.',
          ),
        CockpitCardType.turnByTurn => l10n.pick(
            'Flechas animadas, metros y próxima maniobra en vivo desde Android Auto (Open Headunit).',
            'Animated directional arrows, live distance and maneuver from Android Auto (Open Headunit).',
          ),
        CockpitCardType.mediaControl => l10n.pick(
            'Carátula, pista activa, transporte y volumen rápido directo en el Cockpit.',
            'Artwork, active track, playback controls and quick volume in Cockpit.',
          ),
        CockpitCardType.obdLiveMetrics => l10n.pick(
            'Refrigerante, batería, mariposa TPS, MAP, avance de encendido y velocidad.',
            'Coolant, battery, throttle TPS, MAP, ignition advance and vehicle speed.',
          ),
        CockpitCardType.tripSession => l10n.pick(
            'Hora actual, distancia del viaje, Peak RPM, velocidad máxima y mejor 0-100 km/h.',
            'Clock, trip distance, peak RPM, top speed and best 0-100 km/h.',
          ),
        CockpitCardType.quickApps => l10n.pick(
            'Accesos táctiles directos a tus aplicaciones favoritas instaladas.',
            'Direct shortcuts to your pinned favorite apps.',
          ),
        CockpitCardType.none => l10n.pick(
            'Libera este espacio para dar más protagonismo al tacómetro principal.',
            'Frees this slot to give more screen space to the main tachometer.',
          ),
      };

  static CockpitCardType fromId(String? raw) {
    return CockpitCardType.values.firstWhere(
      (type) => type.id == raw,
      orElse: () => CockpitCardType.none,
    );
  }
}

/// Configuración de las 2 ranuras de tarjetas del Cockpit.
class CockpitLayoutConfig {
  final CockpitCardType topSideCard;
  final CockpitCardType bottomSideCard;

  const CockpitLayoutConfig({
    this.topSideCard = CockpitCardType.gForce,
    this.bottomSideCard = CockpitCardType.miniMap,
  });

  static const CockpitLayoutConfig classicRs = CockpitLayoutConfig(
    topSideCard: CockpitCardType.gForce,
    bottomSideCard: CockpitCardType.miniMap,
  );

  static const CockpitLayoutConfig headUnitNoImu = CockpitLayoutConfig(
    topSideCard: CockpitCardType.mediaControl,
    bottomSideCard: CockpitCardType.tripSession,
  );

  static const CockpitLayoutConfig maxPerformanceFullCluster =
      CockpitLayoutConfig(
    topSideCard: CockpitCardType.none,
    bottomSideCard: CockpitCardType.none,
  );

  static const CockpitLayoutConfig navigationMedia = CockpitLayoutConfig(
    topSideCard: CockpitCardType.mediaControl,
    bottomSideCard: CockpitCardType.miniMap,
  );

  static const CockpitLayoutConfig turnByTurnMedia = CockpitLayoutConfig(
    topSideCard: CockpitCardType.mediaControl,
    bottomSideCard: CockpitCardType.turnByTurn,
  );

  static const CockpitLayoutConfig telemetryFocus = CockpitLayoutConfig(
    topSideCard: CockpitCardType.obdLiveMetrics,
    bottomSideCard: CockpitCardType.tripSession,
  );

  List<CockpitCardType> get activeSideCards => <CockpitCardType>[
        if (topSideCard != CockpitCardType.none) topSideCard,
        if (bottomSideCard != CockpitCardType.none) bottomSideCard,
      ];

  bool containsCard(CockpitCardType type) =>
      topSideCard == type || bottomSideCard == type;

  CockpitLayoutConfig swapped() => CockpitLayoutConfig(
        topSideCard: bottomSideCard,
        bottomSideCard: topSideCard,
      );

  CockpitLayoutConfig copyWith({
    CockpitCardType? topSideCard,
    CockpitCardType? bottomSideCard,
  }) {
    return CockpitLayoutConfig(
      topSideCard: topSideCard ?? this.topSideCard,
      bottomSideCard: bottomSideCard ?? this.bottomSideCard,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'topSideCard': topSideCard.id,
        'bottomSideCard': bottomSideCard.id,
      };

  factory CockpitLayoutConfig.fromJson(Map<String, dynamic> json) {
    return CockpitLayoutConfig(
      topSideCard: CockpitCardType.fromId(json['topSideCard'] as String?),
      bottomSideCard: CockpitCardType.fromId(json['bottomSideCard'] as String?),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is CockpitLayoutConfig &&
        other.topSideCard == topSideCard &&
        other.bottomSideCard == bottomSideCard;
  }

  @override
  int get hashCode => Object.hash(topSideCard, bottomSideCard);
}

/// Perfil de hardware detectado en Android para adaptar UI, rendimiento y volumen.
class DeviceHardwareProfile {
  final bool hasAccelerometer;
  final bool hasGyroscope;
  final bool isVolumeFixed;
  final String detectedPlatform;
  final bool isHeadUnit;
  final String volumeBackend;
  final String manufacturer;
  final String brand;
  final String model;
  final String board;
  final String hardware;
  final String androidRelease;
  final int sdkInt;
  final int musicCurrent;
  final int musicMax;
  final bool loaded;

  const DeviceHardwareProfile({
    this.hasAccelerometer = true,
    this.hasGyroscope = true,
    this.isVolumeFixed = false,
    this.detectedPlatform = 'standard_android',
    this.isHeadUnit = false,
    this.volumeBackend = 'android_stream',
    this.manufacturer = '',
    this.brand = '',
    this.model = '',
    this.board = '',
    this.hardware = '',
    this.androidRelease = '',
    this.sdkInt = 0,
    this.musicCurrent = 10,
    this.musicMax = 15,
    this.loaded = false,
  });

  String get platformDisplayName => switch (detectedPlatform) {
        'fyt' => 'Pantalla FYT / SYU (UIS/Unisoc)',
        'topway' => 'Pantalla Topway (TS10 / TS18 / Allwinner)',
        'xyauto' => 'Pantalla XYAuto / AutoChips (MTK)',
        'microntek' => 'Pantalla Microntek (MTCD / MTCE)',
        'generic_headunit' => 'Pantalla Android Automotriz',
        _ => 'Android Estándar (Teléfono / Tablet)',
      };

  String localizedPlatformName(AppL10n l10n) => switch (detectedPlatform) {
        'fyt' => l10n.pick(
            'Pantalla FYT / SYU (UIS/Unisoc)',
            'FYT / SYU Head Unit (UIS/Unisoc)',
          ),
        'topway' => l10n.pick(
            'Pantalla Topway (TS10 / TS18 / Allwinner)',
            'Topway Head Unit (TS10 / TS18 / Allwinner)',
          ),
        'xyauto' => l10n.pick(
            'Pantalla XYAuto / AutoChips (MTK)',
            'XYAuto / AutoChips Head Unit (MTK)',
          ),
        'microntek' => l10n.pick(
            'Pantalla Microntek (MTCD / MTCE)',
            'Microntek Head Unit (MTCD / MTCE)',
          ),
        'generic_headunit' => l10n.pick(
            'Pantalla Android Automotriz',
            'Android Car Head Unit',
          ),
        _ => l10n.pick(
            'Android Estándar (Teléfono / Tablet)',
            'Standard Android (Phone / Tablet)',
          ),
      };

  String localizedVolumeBackendName(AppL10n l10n) => switch (volumeBackend) {
        'fyt_mcu' => l10n.pick(
            'Bus MCU FYT (com.syu.ms sonido maestro)',
            'FYT MCU Bus (com.syu.ms master audio)',
          ),
        'car_audio' => l10n.pick(
            'CarAudioManager Automotriz',
            'Automotive CarAudioManager',
          ),
        'microntek_mcu' => l10n.pick(
            'MCU Microntek (IR Key Broadcast)',
            'Microntek MCU (IR Key Broadcast)',
          ),
        'master_key_event' => l10n.pick(
            'Volumen Maestro Sistema / Teclas MCU',
            'Master System / MCU Key Volume',
          ),
        _ => l10n.pick(
            'Mezclador Estándar Android (STREAM_MUSIC)',
            'Standard Android Mixer (STREAM_MUSIC)',
          ),
      };

  String get deviceSummary {
    final parts = <String>[
      if (manufacturer.trim().isNotEmpty) manufacturer.trim(),
      if (model.trim().isNotEmpty) model.trim(),
    ];
    final name = parts.isEmpty ? 'Dispositivo Android' : parts.join(' ');
    if (androidRelease.trim().isNotEmpty) {
      return '$name • Android $androidRelease (API $sdkInt)';
    }
    return name;
  }

  /// Determina valores recomendados iniciales sin afectar a usuarios con ajustes guardados.
  ({bool performanceMode, CockpitLayoutConfig layout}) recommendedDefaults() {
    if (!hasAccelerometer && isHeadUnit) {
      return (
        performanceMode: true,
        layout: CockpitLayoutConfig.headUnitNoImu,
      );
    }
    if (!hasAccelerometer && !isHeadUnit) {
      return (
        performanceMode: false,
        layout: const CockpitLayoutConfig(
          topSideCard: CockpitCardType.obdLiveMetrics,
          bottomSideCard: CockpitCardType.miniMap,
        ),
      );
    }
    if (isHeadUnit) {
      return (
        performanceMode: true,
        layout: CockpitLayoutConfig.headUnitNoImu,
      );
    }
    return (
      performanceMode: false,
      layout: CockpitLayoutConfig.classicRs,
    );
  }

  factory DeviceHardwareProfile.fromChannelMap(Map<dynamic, dynamic> raw) {
    return DeviceHardwareProfile(
      hasAccelerometer: (raw['hasAccelerometer'] as bool?) ?? false,
      hasGyroscope: (raw['hasGyroscope'] as bool?) ?? false,
      isVolumeFixed: (raw['isVolumeFixed'] as bool?) ?? false,
      detectedPlatform:
          (raw['detectedPlatform'] as String?) ?? 'standard_android',
      isHeadUnit: (raw['isHeadUnit'] as bool?) ?? false,
      volumeBackend: (raw['volumeBackend'] as String?) ?? 'android_stream',
      manufacturer: (raw['manufacturer'] as String?) ?? '',
      brand: (raw['brand'] as String?) ?? '',
      model: (raw['model'] as String?) ?? '',
      board: (raw['board'] as String?) ?? '',
      hardware: (raw['hardware'] as String?) ?? '',
      androidRelease: (raw['androidRelease'] as String?) ?? '',
      sdkInt: (raw['sdkInt'] as num?)?.toInt() ?? 0,
      musicCurrent: (raw['musicCurrent'] as num?)?.toInt() ?? 10,
      musicMax: (raw['musicMax'] as num?)?.toInt() ?? 15,
      loaded: true,
    );
  }
}

/// Fuente global autoritativa para lecturas y cálculos de velocidad.
enum SpeedSourceMode {
  obd('obd'),
  gps('gps');

  final String id;

  const SpeedSourceMode(this.id);

  String localizedLabel(AppL10n l10n) => switch (this) {
        SpeedSourceMode.obd => 'OBD-II',
        SpeedSourceMode.gps => 'GPS',
      };

  String localizedDescription(AppL10n l10n) => switch (this) {
        SpeedSourceMode.obd => l10n.pick(
            'Usa el sensor de velocidad del vehículo (PID 010D). Respaldo GPS si el enlace OBD no está activo.',
            'Uses vehicle speed from ECU (PID 010D). Falls back to GPS when OBD link is inactive.',
          ),
        SpeedSourceMode.gps => l10n.pick(
            'Usa siempre la velocidad satelital GPS en Cockpit, R.S. Monitor, Eco, 0-100, viaje, odómetro y GALA.',
            'Always uses satellite GPS speed across Cockpit, R.S. Monitor, Eco, 0-100, trip, odometer and GALA.',
          ),
      };

  static SpeedSourceMode fromId(String? raw) {
    return SpeedSourceMode.values.firstWhere(
      (m) => m.id == raw,
      orElse: () => SpeedSourceMode.obd,
    );
  }
}

/// Sensibilidad de compensación de volumen por velocidad (GALA / SDVC).
enum SpeedVolumeSensitivity {
  low('low', 0.12),
  medium('medium', 0.22),
  high('high', 0.34);

  final String id;
  final double maxBoostPercent;

  const SpeedVolumeSensitivity(this.id, this.maxBoostPercent);

  String localizedLabel(AppL10n l10n) => switch (this) {
        SpeedVolumeSensitivity.low => l10n.pick('Suave (+12%)', 'Low (+12%)'),
        SpeedVolumeSensitivity.medium =>
          l10n.pick('Normal (+22%)', 'Medium (+22%)'),
        SpeedVolumeSensitivity.high =>
          l10n.pick('Fuerte (+34%)', 'High (+34%)'),
      };

  static SpeedVolumeSensitivity fromId(String? raw) {
    return SpeedVolumeSensitivity.values.firstWhere(
      (s) => s.id == raw,
      orElse: () => SpeedVolumeSensitivity.medium,
    );
  }
}

/// Configuración persistente de volumen automático por velocidad (GALA / SDVC).
class SpeedAutoVolumeSettings {
  final bool enabled;
  final SpeedVolumeSensitivity sensitivity;
  final int activationSpeedKmh;

  const SpeedAutoVolumeSettings({
    this.enabled = false,
    this.sensitivity = SpeedVolumeSensitivity.medium,
    this.activationSpeedKmh = 40,
  });

  SpeedAutoVolumeSettings normalized() => SpeedAutoVolumeSettings(
        enabled: enabled,
        sensitivity: sensitivity,
        activationSpeedKmh: activationSpeedKmh.clamp(20, 80),
      );

  SpeedAutoVolumeSettings copyWith({
    bool? enabled,
    SpeedVolumeSensitivity? sensitivity,
    int? activationSpeedKmh,
  }) {
    return SpeedAutoVolumeSettings(
      enabled: enabled ?? this.enabled,
      sensitivity: sensitivity ?? this.sensitivity,
      activationSpeedKmh: activationSpeedKmh ?? this.activationSpeedKmh,
    ).normalized();
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'sensitivity': sensitivity.id,
        'activationSpeedKmh': activationSpeedKmh.clamp(20, 80),
      };

  factory SpeedAutoVolumeSettings.fromJson(Map<String, dynamic> json) {
    return SpeedAutoVolumeSettings(
      enabled: (json['enabled'] as bool?) ?? false,
      sensitivity:
          SpeedVolumeSensitivity.fromId(json['sensitivity'] as String?),
      activationSpeedKmh:
          ((json['activationSpeedKmh'] as num?)?.toInt() ?? 40).clamp(20, 80),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SpeedAutoVolumeSettings &&
        other.enabled == enabled &&
        other.sensitivity == sensitivity &&
        other.activationSpeedKmh == activationSpeedKmh;
  }

  @override
  int get hashCode => Object.hash(enabled, sensitivity, activationSpeedKmh);
}

/// Configuración persistente del botón rápido DSP / App en Multimedia.
class MultimediaDspShortcutConfig {
  final bool visible;
  final String? packageName;
  final String? activityName;
  final String? appLabel;

  const MultimediaDspShortcutConfig({
    this.visible = true,
    this.packageName,
    this.activityName,
    this.appLabel,
  });

  bool get isConfigured =>
      packageName != null && packageName!.trim().isNotEmpty;

  String get appKey {
    if (!isConfigured) return '';
    final pkg = packageName!.trim();
    final act = activityName?.trim();
    if (act != null && act.isNotEmpty) {
      return '$pkg/$act';
    }
    return pkg;
  }

  MultimediaDspShortcutConfig copyWith({
    bool? visible,
    String? packageName,
    String? activityName,
    String? appLabel,
    bool clearApp = false,
  }) {
    return MultimediaDspShortcutConfig(
      visible: visible ?? this.visible,
      packageName: clearApp ? null : (packageName ?? this.packageName),
      activityName: clearApp ? null : (activityName ?? this.activityName),
      appLabel: clearApp ? null : (appLabel ?? this.appLabel),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'visible': visible,
        if (packageName != null && packageName!.trim().isNotEmpty)
          'packageName': packageName!.trim(),
        if (activityName != null && activityName!.trim().isNotEmpty)
          'activityName': activityName!.trim(),
        if (appLabel != null && appLabel!.trim().isNotEmpty)
          'appLabel': appLabel!.trim(),
      };

  factory MultimediaDspShortcutConfig.fromJson(Map<String, dynamic> json) {
    final rawPkg = (json['packageName'] as String?)?.trim();
    final rawAct = (json['activityName'] as String?)?.trim();
    final rawLabel = (json['appLabel'] as String?)?.trim();
    return MultimediaDspShortcutConfig(
      visible: (json['visible'] as bool?) ?? true,
      packageName: (rawPkg != null && rawPkg.isNotEmpty) ? rawPkg : null,
      activityName: (rawAct != null && rawAct.isNotEmpty) ? rawAct : null,
      appLabel: (rawLabel != null && rawLabel.isNotEmpty) ? rawLabel : null,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is MultimediaDspShortcutConfig &&
        other.visible == visible &&
        other.packageName == packageName &&
        other.activityName == activityName &&
        other.appLabel == appLabel;
  }

  @override
  int get hashCode => Object.hash(visible, packageName, activityName, appLabel);
}

/// Configuración persistente de integración externa con **Open Headunit** (Android Auto).
class OpenHeadunitSettings {
  final bool showDockTab;
  final bool showTurnByTurnHud;
  final bool autoSyncNightMode;
  final bool launchSplitScreenByDefault;
  final bool enableMediaKeyBridge;
  final bool autoConnectBackground;
  final String defaultTargetHost;

  const OpenHeadunitSettings({
    this.showDockTab = true,
    this.showTurnByTurnHud = true,
    this.autoSyncNightMode = true,
    this.launchSplitScreenByDefault = false,
    this.enableMediaKeyBridge = true,
    this.autoConnectBackground = false,
    this.defaultTargetHost = '',
  });

  OpenHeadunitSettings copyWith({
    bool? showDockTab,
    bool? showTurnByTurnHud,
    bool? autoSyncNightMode,
    bool? launchSplitScreenByDefault,
    bool? enableMediaKeyBridge,
    bool? autoConnectBackground,
    String? defaultTargetHost,
  }) {
    return OpenHeadunitSettings(
      showDockTab: showDockTab ?? this.showDockTab,
      showTurnByTurnHud: showTurnByTurnHud ?? this.showTurnByTurnHud,
      autoSyncNightMode: autoSyncNightMode ?? this.autoSyncNightMode,
      launchSplitScreenByDefault:
          launchSplitScreenByDefault ?? this.launchSplitScreenByDefault,
      enableMediaKeyBridge: enableMediaKeyBridge ?? this.enableMediaKeyBridge,
      autoConnectBackground:
          autoConnectBackground ?? this.autoConnectBackground,
      defaultTargetHost: (defaultTargetHost ?? this.defaultTargetHost).trim(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'showDockTab': showDockTab,
        'showTurnByTurnHud': showTurnByTurnHud,
        'autoSyncNightMode': autoSyncNightMode,
        'launchSplitScreenByDefault': launchSplitScreenByDefault,
        'enableMediaKeyBridge': enableMediaKeyBridge,
        'autoConnectBackground': autoConnectBackground,
        'defaultTargetHost': defaultTargetHost.trim(),
      };

  factory OpenHeadunitSettings.fromJson(Map<String, dynamic> json) {
    return OpenHeadunitSettings(
      showDockTab: (json['showDockTab'] as bool?) ?? true,
      showTurnByTurnHud: (json['showTurnByTurnHud'] as bool?) ?? true,
      autoSyncNightMode: (json['autoSyncNightMode'] as bool?) ?? true,
      launchSplitScreenByDefault:
          (json['launchSplitScreenByDefault'] as bool?) ?? false,
      enableMediaKeyBridge: (json['enableMediaKeyBridge'] as bool?) ?? true,
      autoConnectBackground: (json['autoConnectBackground'] as bool?) ?? false,
      defaultTargetHost: ((json['defaultTargetHost'] as String?) ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is OpenHeadunitSettings &&
        other.showDockTab == showDockTab &&
        other.showTurnByTurnHud == showTurnByTurnHud &&
        other.autoSyncNightMode == autoSyncNightMode &&
        other.launchSplitScreenByDefault == launchSplitScreenByDefault &&
        other.enableMediaKeyBridge == enableMediaKeyBridge &&
        other.autoConnectBackground == autoConnectBackground &&
        other.defaultTargetHost == defaultTargetHost;
  }

  @override
  int get hashCode => Object.hash(
        showDockTab,
        showTurnByTurnHud,
        autoSyncNightMode,
        launchSplitScreenByDefault,
        enableMediaKeyBridge,
        autoConnectBackground,
        defaultTargetHost,
      );
}

/// Estado global de ajustes de **RS Digital Cockpit**.
class AppSettingsState {
  final bool performanceMode;
  final bool tachometer30FpsCap;
  final bool miniMap2dLite;
  final VolumeControlMode volumeControlMode;
  final bool showMultimediaVolumeBar;
  final SpeedSourceMode speedSourceMode;
  final SpeedAutoVolumeSettings speedAutoVolume;
  final bool multimediaGesturesEnabled;
  final bool multimediaVisualizerEnabled;
  final MultimediaDspShortcutConfig multimediaDspShortcut;
  final OpenHeadunitSettings openHeadunit;
  final KeepScreenOnMode keepScreenOnMode;
  final CockpitLayoutConfig cockpitLayout;
  final bool hasCustomPerformanceSetting;
  final bool hasCustomCockpitLayout;
  final DeviceHardwareProfile hardwareProfile;

  const AppSettingsState({
    this.performanceMode = false,
    this.tachometer30FpsCap = false,
    this.miniMap2dLite = false,
    this.volumeControlMode = VolumeControlMode.auto,
    this.showMultimediaVolumeBar = true,
    this.speedSourceMode = SpeedSourceMode.obd,
    this.speedAutoVolume = const SpeedAutoVolumeSettings(),
    this.multimediaGesturesEnabled = true,
    this.multimediaVisualizerEnabled = true,
    this.multimediaDspShortcut = const MultimediaDspShortcutConfig(),
    this.openHeadunit = const OpenHeadunitSettings(),
    this.keepScreenOnMode = KeepScreenOnMode.cockpitMediaEcu,
    this.cockpitLayout = CockpitLayoutConfig.classicRs,
    this.hasCustomPerformanceSetting = false,
    this.hasCustomCockpitLayout = false,
    this.hardwareProfile = const DeviceHardwareProfile(),
  });

  bool get effectiveDisableHeavyEffects => performanceMode;

  bool get effective30FpsCap => performanceMode || tachometer30FpsCap;

  bool get effectiveMiniMap2dLite => performanceMode || miniMap2dLite;

  AppSettingsState copyWith({
    bool? performanceMode,
    bool? tachometer30FpsCap,
    bool? miniMap2dLite,
    VolumeControlMode? volumeControlMode,
    bool? showMultimediaVolumeBar,
    SpeedSourceMode? speedSourceMode,
    SpeedAutoVolumeSettings? speedAutoVolume,
    bool? multimediaGesturesEnabled,
    bool? multimediaVisualizerEnabled,
    MultimediaDspShortcutConfig? multimediaDspShortcut,
    OpenHeadunitSettings? openHeadunit,
    KeepScreenOnMode? keepScreenOnMode,
    CockpitLayoutConfig? cockpitLayout,
    bool? hasCustomPerformanceSetting,
    bool? hasCustomCockpitLayout,
    DeviceHardwareProfile? hardwareProfile,
  }) {
    return AppSettingsState(
      performanceMode: performanceMode ?? this.performanceMode,
      tachometer30FpsCap: tachometer30FpsCap ?? this.tachometer30FpsCap,
      miniMap2dLite: miniMap2dLite ?? this.miniMap2dLite,
      volumeControlMode: volumeControlMode ?? this.volumeControlMode,
      showMultimediaVolumeBar:
          showMultimediaVolumeBar ?? this.showMultimediaVolumeBar,
      speedSourceMode: speedSourceMode ?? this.speedSourceMode,
      speedAutoVolume: speedAutoVolume ?? this.speedAutoVolume,
      multimediaGesturesEnabled:
          multimediaGesturesEnabled ?? this.multimediaGesturesEnabled,
      multimediaVisualizerEnabled:
          multimediaVisualizerEnabled ?? this.multimediaVisualizerEnabled,
      multimediaDspShortcut:
          multimediaDspShortcut ?? this.multimediaDspShortcut,
      openHeadunit: openHeadunit ?? this.openHeadunit,
      keepScreenOnMode: keepScreenOnMode ?? this.keepScreenOnMode,
      cockpitLayout: cockpitLayout ?? this.cockpitLayout,
      hasCustomPerformanceSetting:
          hasCustomPerformanceSetting ?? this.hasCustomPerformanceSetting,
      hasCustomCockpitLayout:
          hasCustomCockpitLayout ?? this.hasCustomCockpitLayout,
      hardwareProfile: hardwareProfile ?? this.hardwareProfile,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'performanceMode': performanceMode,
        'tachometer30FpsCap': tachometer30FpsCap,
        'miniMap2dLite': miniMap2dLite,
        'volumeControlMode': volumeControlMode.channelValue,
        'showMultimediaVolumeBar': showMultimediaVolumeBar,
        'speedSourceMode': speedSourceMode.id,
        'speedAutoVolume': speedAutoVolume.toJson(),
        'multimediaGesturesEnabled': multimediaGesturesEnabled,
        'multimediaVisualizerEnabled': multimediaVisualizerEnabled,
        'multimediaDspShortcut': multimediaDspShortcut.toJson(),
        'openHeadunit': openHeadunit.toJson(),
        'keepScreenOnMode': keepScreenOnMode.id,
        'cockpitLayout': cockpitLayout.toJson(),
        'hasCustomPerformanceSetting': hasCustomPerformanceSetting,
        'hasCustomCockpitLayout': hasCustomCockpitLayout,
      };

  factory AppSettingsState.fromJson(Map<String, dynamic> json) {
    final layoutRaw = json['cockpitLayout'];
    final layout = layoutRaw is Map<String, dynamic>
        ? CockpitLayoutConfig.fromJson(layoutRaw)
        : (layoutRaw is Map
            ? CockpitLayoutConfig.fromJson(Map<String, dynamic>.from(layoutRaw))
            : CockpitLayoutConfig.classicRs);

    final galaRaw = json['speedAutoVolume'];
    final gala = galaRaw is Map<String, dynamic>
        ? SpeedAutoVolumeSettings.fromJson(galaRaw)
        : (galaRaw is Map
            ? SpeedAutoVolumeSettings.fromJson(
                Map<String, dynamic>.from(galaRaw),
              )
            : const SpeedAutoVolumeSettings());

    final dspRaw = json['multimediaDspShortcut'];
    final dsp = dspRaw is Map<String, dynamic>
        ? MultimediaDspShortcutConfig.fromJson(dspRaw)
        : (dspRaw is Map
            ? MultimediaDspShortcutConfig.fromJson(
                Map<String, dynamic>.from(dspRaw),
              )
            : const MultimediaDspShortcutConfig());

    final ohuRaw = json['openHeadunit'];
    final ohu = ohuRaw is Map<String, dynamic>
        ? OpenHeadunitSettings.fromJson(ohuRaw)
        : (ohuRaw is Map
            ? OpenHeadunitSettings.fromJson(
                Map<String, dynamic>.from(ohuRaw),
              )
            : const OpenHeadunitSettings());

    return AppSettingsState(
      performanceMode: (json['performanceMode'] as bool?) ?? false,
      tachometer30FpsCap: (json['tachometer30FpsCap'] as bool?) ?? false,
      miniMap2dLite: (json['miniMap2dLite'] as bool?) ?? false,
      volumeControlMode: VolumeControlMode.fromChannelValue(
        json['volumeControlMode'] as String?,
      ),
      showMultimediaVolumeBar:
          (json['showMultimediaVolumeBar'] as bool?) ?? true,
      speedSourceMode:
          SpeedSourceMode.fromId(json['speedSourceMode'] as String?),
      speedAutoVolume: gala,
      multimediaGesturesEnabled:
          (json['multimediaGesturesEnabled'] as bool?) ?? true,
      multimediaVisualizerEnabled:
          (json['multimediaVisualizerEnabled'] as bool?) ?? true,
      multimediaDspShortcut: dsp,
      openHeadunit: ohu,
      keepScreenOnMode: KeepScreenOnMode.fromId(
        json['keepScreenOnMode'] as String?,
      ),
      cockpitLayout: layout,
      hasCustomPerformanceSetting:
          (json['hasCustomPerformanceSetting'] as bool?) ?? false,
      hasCustomCockpitLayout:
          (json['hasCustomCockpitLayout'] as bool?) ?? false,
    );
  }
}
