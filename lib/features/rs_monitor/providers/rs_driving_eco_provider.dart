import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../map_track/map_providers.dart';
import '../../sensors/g_force_sensor_service.dart';
import '../../settings/models/app_settings_models.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../telemetry/models/obd_telemetry_frame.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/providers/vehicle_speed_provider.dart';
import '../../telemetry/services/elm327_service.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import 'rs_trip_session_provider.dart';

/// Sugerencia de cambio de marcha del indicador de cambio en **Driving Eco**.
/// Importante: sin flechas Unicode para compatibilidad total con la fuente LCD matricial.
enum EcoShiftAdvice {
  idle,
  optimal,
  shiftUp,
  shiftDown,
  coasting;

  String localizedShortLabel(AppL10n l10n) => switch (this) {
        EcoShiftAdvice.idle => l10n.pick('EN ESPERA', 'IDLE'),
        EcoShiftAdvice.optimal => l10n.pick('MARCHA OK', 'GEAR OK'),
        EcoShiftAdvice.shiftUp => l10n.pick('SUBIR MARCHA', 'SHIFT UP'),
        EcoShiftAdvice.shiftDown => l10n.pick('BAJAR MARCHA', 'DOWNSHIFT'),
        EcoShiftAdvice.coasting => l10n.pick('INERCIA 0 L', 'COAST 0 L'),
      };
}

/// Consejo contextual de conducción ecológica basado en **Driving Eco**.
enum EcoCoachTip {
  waitingForDrive,
  coastingNoFuel,
  shiftUpEarly,
  shiftDownLug,
  easeThrottle,
  smoothBraking,
  warmUpEngine,
  greatEcoPace;

  String localizedTitle(AppL10n l10n) => switch (this) {
        EcoCoachTip.waitingForDrive => l10n.pick(
            'EN ESPERA DE MARCHA',
            'WAITING FOR DRIVE',
          ),
        EcoCoachTip.coastingNoFuel => l10n.pick(
            'INERCIA SIN CONSUMO',
            'ZERO-FUEL COASTING',
          ),
        EcoCoachTip.shiftUpEarly => l10n.pick(
            'SUBE DE MARCHA',
            'SHIFT UP NOW',
          ),
        EcoCoachTip.shiftDownLug => l10n.pick(
            'BAJA UNA MARCHA',
            'DOWNSHIFT NOW',
          ),
        EcoCoachTip.easeThrottle => l10n.pick(
            'ACELERACIÓN FUERTE',
            'HEAVY THROTTLE',
          ),
        EcoCoachTip.smoothBraking => l10n.pick(
            'FRENADO TARDÍO',
            'LATE BRAKING',
          ),
        EcoCoachTip.warmUpEngine => l10n.pick(
            'MOTOR EN CALENTAMIENTO',
            'WARM-UP PHASE',
          ),
        EcoCoachTip.greatEcoPace => l10n.pick(
            'RITMO ECO ÓPTIMO',
            'OPTIMAL ECO PACE',
          ),
      };

  String localizedHint(AppL10n l10n) => switch (this) {
        EcoCoachTip.waitingForDrive => l10n.pick(
            'Inicia la marcha (5+ km/h) para evaluar pedal, cambios y anticipación.',
            'Start driving (5+ km/h) to score throttle, shifting and anticipation.',
          ),
        EcoCoachTip.coastingNoFuel => l10n.pick(
            'Avance con marcha engranada sin acelerar: corte de inyección (0 L/100).',
            'Rolling in gear off-throttle: fuel injection cut-off active (0 L/100).',
          ),
        EcoCoachTip.shiftUpEarly => l10n.pick(
            'En crucero constante o sobre 2,500 RPM, sube una marcha para ahorrar combustible.',
            'At steady cruise or above 2,500 RPM, shift up a gear to save fuel.',
          ),
        EcoCoachTip.shiftDownLug => l10n.pick(
            'Mucha carga a bajas RPM: baja una marcha para evitar esfuerzo excesivo.',
            'High load at low RPM: downshift so the engine pulls efficiently.',
          ),
        EcoCoachTip.easeThrottle => l10n.pick(
            'Pisa el acelerador con más suavidad al ganar velocidad.',
            'Press the accelerator more progressively when picking up speed.',
          ),
        EcoCoachTip.smoothBraking => l10n.pick(
            'Suelta el pedal antes al ver tránsito o curvas para frenar menos.',
            'Lift off earlier before stops or corners to coast instead of braking late.',
          ),
        EcoCoachTip.warmUpEngine => l10n.pick(
            'Motor frío: acelera suave y cambia pronto hasta llegar a temperatura.',
            'Cold engine: use gentle throttle and early shifts until warm.',
          ),
        EcoCoachTip.greatEcoPace => l10n.pick(
            'Buen equilibrio entre pedal progresivo, marcha larga y anticipación.',
            'Good balance of progressive throttle, tall gearing and anticipation.',
          ),
      };
}

/// Estado inmutable del entrenador **Driving Eco**.
@immutable
class DrivingEcoState {
  final double overallScore;
  final double accelerationScore;
  final double gearShiftScore;
  final double anticipationScore;
  final double instantAccelerationScore;
  final double instantGearShiftScore;
  final double instantAnticipationScore;
  final double instantaneousEcoRatio;
  final double coastingDistanceKm;
  final double totalTripDistanceKm;
  final double activeDrivingSec;
  final double ecoZoneSec;
  final int liveGear;
  final double liveRpm;
  final double liveThrottleTps;
  final double liveEngineLoad;
  final double liveSpeedKmh;
  final double liveAccelKmhPerSec;
  final bool isDrivingNow;
  final bool isCoastingNow;
  final bool isHeavyThrottleNow;
  final bool isHardBrakingNow;
  final bool hasLiveTps;
  final EcoShiftAdvice shiftAdvice;
  final EcoCoachTip currentTip;
  final String activeSourceLabel;

  const DrivingEcoState({
    this.overallScore = 100.0,
    this.accelerationScore = 100.0,
    this.gearShiftScore = 100.0,
    this.anticipationScore = 100.0,
    this.instantAccelerationScore = 100.0,
    this.instantGearShiftScore = 100.0,
    this.instantAnticipationScore = 100.0,
    this.instantaneousEcoRatio = 1.0,
    this.coastingDistanceKm = 0.0,
    this.totalTripDistanceKm = 0.0,
    this.activeDrivingSec = 0.0,
    this.ecoZoneSec = 0.0,
    this.liveGear = 0,
    this.liveRpm = 0.0,
    this.liveThrottleTps = 0.0,
    this.liveEngineLoad = 0.0,
    this.liveSpeedKmh = 0.0,
    this.liveAccelKmhPerSec = 0.0,
    this.isDrivingNow = false,
    this.isCoastingNow = false,
    this.isHeavyThrottleNow = false,
    this.isHardBrakingNow = false,
    this.hasLiveTps = false,
    this.shiftAdvice = EcoShiftAdvice.idle,
    this.currentTip = EcoCoachTip.waitingForDrive,
    this.activeSourceLabel = 'GPS+IMU',
  });

  bool get hasSamples => activeDrivingSec >= 1.0;

  double get ecoTimePercent => activeDrivingSec > 0
      ? (ecoZoneSec / activeDrivingSec * 100.0).clamp(0.0, 100.0)
      : 0.0;

  int get ecoLeaves => leavesForScore(overallScore);

  String localizedRatingLabel(AppL10n l10n) {
    if (!hasSamples) return l10n.pick('EN ESPERA', 'STANDBY');
    if (overallScore >= 85.0) return l10n.pick('EXCELENTE', 'EXCELLENT');
    if (overallScore >= 70.0) return l10n.pick('BIEN', 'GOOD');
    if (overallScore >= 50.0) return l10n.pick('MEJORABLE', 'FAIR');
    return l10n.pick('DEPORTIVO', 'AGGRESSIVE');
  }

  static int leavesForScore(double score) {
    if (score >= 90.0) return 5;
    if (score >= 75.0) return 4;
    if (score >= 60.0) return 3;
    if (score >= 40.0) return 2;
    if (score >= 20.0) return 1;
    return 0;
  }

  DrivingEcoState copyWith({
    double? overallScore,
    double? accelerationScore,
    double? gearShiftScore,
    double? anticipationScore,
    double? instantAccelerationScore,
    double? instantGearShiftScore,
    double? instantAnticipationScore,
    double? instantaneousEcoRatio,
    double? coastingDistanceKm,
    double? totalTripDistanceKm,
    double? activeDrivingSec,
    double? ecoZoneSec,
    int? liveGear,
    double? liveRpm,
    double? liveThrottleTps,
    double? liveEngineLoad,
    double? liveSpeedKmh,
    double? liveAccelKmhPerSec,
    bool? isDrivingNow,
    bool? isCoastingNow,
    bool? isHeavyThrottleNow,
    bool? isHardBrakingNow,
    bool? hasLiveTps,
    EcoShiftAdvice? shiftAdvice,
    EcoCoachTip? currentTip,
    String? activeSourceLabel,
  }) {
    return DrivingEcoState(
      overallScore: overallScore ?? this.overallScore,
      accelerationScore: accelerationScore ?? this.accelerationScore,
      gearShiftScore: gearShiftScore ?? this.gearShiftScore,
      anticipationScore: anticipationScore ?? this.anticipationScore,
      instantAccelerationScore:
          instantAccelerationScore ?? this.instantAccelerationScore,
      instantGearShiftScore:
          instantGearShiftScore ?? this.instantGearShiftScore,
      instantAnticipationScore:
          instantAnticipationScore ?? this.instantAnticipationScore,
      instantaneousEcoRatio:
          instantaneousEcoRatio ?? this.instantaneousEcoRatio,
      coastingDistanceKm: coastingDistanceKm ?? this.coastingDistanceKm,
      totalTripDistanceKm: totalTripDistanceKm ?? this.totalTripDistanceKm,
      activeDrivingSec: activeDrivingSec ?? this.activeDrivingSec,
      ecoZoneSec: ecoZoneSec ?? this.ecoZoneSec,
      liveGear: liveGear ?? this.liveGear,
      liveRpm: liveRpm ?? this.liveRpm,
      liveThrottleTps: liveThrottleTps ?? this.liveThrottleTps,
      liveEngineLoad: liveEngineLoad ?? this.liveEngineLoad,
      liveSpeedKmh: liveSpeedKmh ?? this.liveSpeedKmh,
      liveAccelKmhPerSec: liveAccelKmhPerSec ?? this.liveAccelKmhPerSec,
      isDrivingNow: isDrivingNow ?? this.isDrivingNow,
      isCoastingNow: isCoastingNow ?? this.isCoastingNow,
      isHeavyThrottleNow: isHeavyThrottleNow ?? this.isHeavyThrottleNow,
      isHardBrakingNow: isHardBrakingNow ?? this.isHardBrakingNow,
      hasLiveTps: hasLiveTps ?? this.hasLiveTps,
      shiftAdvice: shiftAdvice ?? this.shiftAdvice,
      currentTip: currentTip ?? this.currentTip,
      activeSourceLabel: activeSourceLabel ?? this.activeSourceLabel,
    );
  }
}

/// Controlador de **Driving Eco**:
/// Evalúa en tiempo real Aceleración (35%), Cambio de marcha (35%) y Anticipación (30%)
/// mediante cinemática por ventana, histéresis DFCO anti-ruido y pesos asimétricos por evento.
class DrivingEcoNotifier extends Notifier<DrivingEcoState> {
  static const double _maxRollingWindowSec = 160.0;

  DateTime? _lastSampleAt;
  DateTime _lastGForceTriggerAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _lastActiveThrottleAt;

  double _weightedAccel = 0.0;
  double _accelWeightSec = 0.0;
  double _weightedGear = 0.0;
  double _gearWeightSec = 0.0;
  double _weightedAnticipation = 0.0;
  double _anticWeightSec = 0.0;
  double _activeDrivingSec = 0.0;

  double? _idleClosedTps;
  bool _hasSeenNonZeroTps = false;
  double _coastingStreakSec = 0.0;
  final Jc5GearTracker _gearTracker = Jc5GearTracker();
  double _steadyUpshiftEligibleSec = 0.0;
  bool _steadyUpshiftLatched = false;
  int _lastGearForUpshift = 0;

  final List<({DateTime ts, double value})> _speedHistory =
      <({DateTime ts, double value})>[];
  final List<({DateTime ts, double value})> _rpmHistory =
      <({DateTime ts, double value})>[];
  final List<({DateTime ts, double value})> _tpsHistory =
      <({DateTime ts, double value})>[];

  @override
  DrivingEcoState build() {
    ref.listen<AsyncValue<ObdTelemetryFrame>>(
      obdTelemetryStreamProvider,
      (_, next) => _ingestFromLive(frameOverride: next.valueOrNull),
    );
    ref.listen<TrackMapTelemetryState>(
      trackMapTelemetryProvider,
      (_, next) => _ingestFromLive(trackOverride: next),
    );
    ref.listen<GForceTelemetryState>(
      gForceSensorProvider,
      (_, next) {
        final now = DateTime.now();
        if (now.difference(_lastGForceTriggerAt).inMilliseconds < 180) {
          return;
        }
        _lastGForceTriggerAt = now;
        _ingestFromLive(gOverride: next);
      },
    );
    ref.listen<DateTime>(
      tripSessionProvider.select((s) => s.startedAt),
      (prev, next) {
        if (prev != null && prev != next) {
          resetEcoSession();
        }
      },
    );

    return const DrivingEcoState();
  }

  void _ingestFromLive({
    ObdTelemetryFrame? frameOverride,
    TrackMapTelemetryState? trackOverride,
    GForceTelemetryState? gOverride,
  }) {
    final obdAdapter = ref.read(obdConnectionModeProvider);
    final frame =
        frameOverride ?? ref.read(obdTelemetryStreamProvider).valueOrNull;
    final obdActive = frame != null &&
        (frame.isSimulator ||
            obdAdapter.linkStatus == ObdLinkStatus.connectedEcuReady);
    final TrackMapTelemetryState track =
        trackOverride ?? ref.read(trackMapTelemetryProvider);
    final gpsSpeedKmh = track.hasRealGpsFix
        ? (track.currentSpeedMps * 3.6).clamp(0.0, 320.0)
        : null;
    final GForceTelemetryState gState =
        gOverride ?? ref.read(gForceSensorProvider);
    final coldThreshold = ref.read(
      vehicleGarageProvider.select((s) => s.engineConfig.coldTempThresholdC),
    );
    final speedSourceMode = ref.read(appSettingsProvider).speedSourceMode;

    ingestTelemetrySample(
      frame: frame,
      obdActive: obdActive,
      gpsSpeedKmh: gpsSpeedKmh,
      speedSourceMode: speedSourceMode,
      gState: gState,
      coldThresholdC: coldThreshold,
    );
  }

  static double _windowedSlope(
    List<({DateTime ts, double value})> history,
    DateTime now,
    double currentVal, {
    double maxAgeSec = 1.8,
    double targetAgeSec = 0.9,
  }) {
    history.add((ts: now, value: currentVal));
    final maxAgeMs = (maxAgeSec * 1000).round();
    history.removeWhere((e) => now.difference(e.ts).inMilliseconds > maxAgeMs);

    if (history.length < 2) return 0.0;

    ({DateTime ts, double value})? bestRef;
    var bestAgeDiff = double.infinity;

    for (var i = 0; i < history.length - 1; i++) {
      final candidate = history[i];
      final ageSec = now.difference(candidate.ts).inMilliseconds / 1000.0;
      if (ageSec < 0.35) continue;
      final diff = (ageSec - targetAgeSec).abs();
      if (diff < bestAgeDiff) {
        bestAgeDiff = diff;
        bestRef = candidate;
      }
    }

    if (bestRef == null) {
      final oldest = history.first;
      final ageSec = now.difference(oldest.ts).inMilliseconds / 1000.0;
      if (ageSec < 0.05) return 0.0;
      return (currentVal - oldest.value) / ageSec;
    }

    final ageSec = now.difference(bestRef.ts).inMilliseconds / 1000.0;
    if (ageSec <= 0.0) return 0.0;
    return (currentVal - bestRef.value) / ageSec;
  }

  static double _eventWeight(double score) {
    if (score < 45.0) return 3.8;
    if (score < 68.0) return 2.4;
    if (score < 82.0) return 1.5;
    return 1.0;
  }

  static ({double sum, double weight}) _accumulateWeighted(
    double curSum,
    double curWeight,
    double sample,
    double weight, {
    double maxWindow = _maxRollingWindowSec,
  }) {
    if (weight <= 0.0) return (sum: curSum, weight: curWeight);
    var sum = curSum;
    var wSum = curWeight;
    if (wSum > 0.0 && wSum + weight > maxWindow) {
      final keepWeight = (maxWindow - weight).clamp(0.0, maxWindow);
      final scale = keepWeight / wSum;
      sum *= scale;
      wSum *= scale;
    }
    sum += sample * weight;
    wSum += weight;
    return (sum: sum, weight: wSum);
  }

  /// Evalúa e integra una muestra de telemetría (método determinista apto para pruebas unitarias).
  void ingestTelemetrySample({
    required ObdTelemetryFrame? frame,
    required bool obdActive,
    double? gpsSpeedKmh,
    SpeedSourceMode speedSourceMode = SpeedSourceMode.obd,
    GForceTelemetryState? gState,
    double coldThresholdC = 75.0,
    DateTime? now,
  }) {
    final ts = now ?? frame?.timestamp ?? DateTime.now();
    final double rawDtSec;
    if (_lastSampleAt == null) {
      rawDtSec = 0.5;
    } else {
      rawDtSec = ts.difference(_lastSampleAt!).inMilliseconds / 1000.0;
      if (rawDtSec <= 0.0) return;
      if (now == null && rawDtSec < 0.04) return;
    }
    if (_lastSampleAt != null && rawDtSec > 3.0) {
      _speedHistory.clear();
      _rpmHistory.clear();
      _tpsHistory.clear();
      _coastingStreakSec = 0.0;
    }
    final dtSec = rawDtSec.clamp(0.05, 1.5);
    _lastSampleAt = ts;

    final f = frame;
    final hasObd = obdActive && f != null;
    final rpm = hasObd ? f.rpm : 0.0;
    final tps = hasObd ? f.throttleTps : 0.0;
    final load = hasObd ? f.engineLoad : 0.0;
    final coolantTempC = hasObd ? f.coolantTempC : 0.0;

    final resolvedSpeed = resolveVehicleSpeed(
      sourceMode: speedSourceMode,
      frame: f,
      obdActive: hasObd,
      gpsSpeedKmh: gpsSpeedKmh,
    );
    final effectiveSpeed = resolvedSpeed.safeSpeedKmh;

    final sourceLabel = hasObd
        ? (f.isSimulator
            ? 'SIM'
            : (speedSourceMode == SpeedSourceMode.gps ? 'OBD+GPS' : 'OBD2'))
        : 'GPS+IMU';

    if (hasObd && tps > 0.5) {
      _hasSeenNonZeroTps = true;
    }
    if (hasObd &&
        effectiveSpeed < 3.0 &&
        rpm >= 550.0 &&
        rpm <= 1150.0 &&
        tps > 0.5 &&
        tps <= 16.0) {
      _idleClosedTps =
          _idleClosedTps == null ? tps : math.min(_idleClosedTps!, tps);
    }
    final hasLiveTps = hasObd &&
        (_hasSeenNonZeroTps || (rpm < 1800.0 && effectiveSpeed < 25.0));

    final windowedDvDt = _windowedSlope(_speedHistory, ts, effectiveSpeed);
    final windowedDRpmDt = hasObd ? _windowedSlope(_rpmHistory, ts, rpm) : 0.0;
    final windowedDTpsDt =
        (hasObd && hasLiveTps) ? _windowedSlope(_tpsHistory, ts, tps) : 0.0;

    final int gear;
    if (hasObd) {
      if ((speedSourceMode == SpeedSourceMode.obd || f.isSimulator) &&
          f.estimatedGear > 0) {
        gear = f.estimatedGear;
      } else if (rpm > 400.0 && effectiveSpeed >= 5.0) {
        gear = _gearTracker.update(
          rpm: rpm,
          speedKmh: effectiveSpeed.round(),
          now: ts,
          dRpmPerSec: windowedDRpmDt,
        );
      } else {
        gear = 0;
      }
    } else {
      gear = 0;
    }

    final lonG = gState?.longitudinalG ?? 0.0;
    final latG = gState?.lateralG ?? 0.0;
    final hasHwImu =
        gState != null && gState.usingHardwareSensor && gState.isCalibrated;

    final isDriving = effectiveSpeed >= 5.0 || (hasObd && rpm >= 1200.0);

    if (!isDriving) {
      _coastingStreakSec = 0.0;
      state = state.copyWith(
        liveGear: gear,
        liveRpm: rpm,
        liveThrottleTps: tps,
        liveEngineLoad: load,
        liveSpeedKmh: effectiveSpeed,
        liveAccelKmhPerSec: 0.0,
        isDrivingNow: false,
        isCoastingNow: false,
        isHeavyThrottleNow: false,
        isHardBrakingNow: false,
        hasLiveTps: hasLiveTps,
        shiftAdvice: EcoShiftAdvice.idle,
        currentTip:
            state.hasSamples ? state.currentTip : EcoCoachTip.waitingForDrive,
        activeSourceLabel: sourceLabel,
      );
      return;
    }

    final imuDecelKmhPerSec = hasHwImu ? (-lonG * 35.3) : 0.0;
    final imuAccelKmhPerSec = hasHwImu ? (lonG * 35.3) : 0.0;
    final decelKmhPerSec =
        math.max(-windowedDvDt, imuDecelKmhPerSec).clamp(0.0, 60.0);
    final accelKmhPerSec =
        math.max(windowedDvDt, imuAccelKmhPerSec).clamp(0.0, 60.0);

    final closedTpsThreshold =
        _idleClosedTps != null ? (_idleClosedTps! + 1.8).clamp(4.0, 14.5) : 4.5;
    final tpsAboveIdle = _idleClosedTps != null
        ? (tps - _idleClosedTps!).clamp(0.0, 100.0)
        : tps;

    final bool isClutchTransient = hasObd &&
        ((effectiveSpeed >= 8.0 && windowedDRpmDt <= -450.0) ||
            (effectiveSpeed >= 15.0 &&
                rpm < 1050.0 &&
                (!hasLiveTps || tpsAboveIdle <= 8.0) &&
                load <= 30.0) ||
            _gearTracker.isClutchDisengaged);

    // Detección física estricta de inercia sin consumo (DFCO):
    // Nunca puede activarse acelerando, subiendo RPM, con embrague pisado, con carga ni en frenada fuerte.
    final bool notAccelerating = windowedDvDt <= 0.4 &&
        windowedDRpmDt <= 30.0 &&
        (!hasHwImu || lonG <= 0.02);
    final bool notHardBraking = decelKmhPerSec <= 5.8;
    final bool rawCoasting;
    if (effectiveSpeed >= 18.0 &&
        !isClutchTransient &&
        notAccelerating &&
        notHardBraking) {
      if (hasObd) {
        final gearAndRpmOk = gear >= 2 && rpm >= 1400.0;
        final loadOk = load <= 0.1 || load <= 28.0;
        final offThrottleOk = hasLiveTps
            ? (tps <= closedTpsThreshold && windowedDTpsDt <= 1.5)
            : (windowedDvDt <= -0.8 && windowedDRpmDt <= -25.0);
        rawCoasting = gearAndRpmOk && loadOk && offThrottleOk;
      } else {
        final gpsCoasting = windowedDvDt <= -0.8 && windowedDvDt >= -5.5;
        final imuCoasting =
            hasHwImu && lonG <= -0.025 && lonG >= -0.17 && windowedDvDt <= 0.2;
        rawCoasting = gpsCoasting || imuCoasting;
      }
    } else {
      rawCoasting = false;
    }

    if (rawCoasting) {
      _coastingStreakSec += dtSec;
    } else {
      _coastingStreakSec = 0.0;
    }
    final isCoasting = rawCoasting && _coastingStreakSec >= 0.45;

    final distKmDelta = effectiveSpeed * dtSec / 3600.0;
    final nextTotalDistKm = state.totalTripDistanceKm + distKmDelta;
    final nextCoastingKm =
        state.coastingDistanceKm + (isCoasting ? distKmDelta : 0.0);

    // 1. Aceleración (35%) - sensible al pedal, pisotones rápidos, carga y empuje real
    double instAccel;
    if (hasObd && hasLiveTps) {
      final effTps =
          _idleClosedTps != null ? (tpsAboveIdle + 6.0).clamp(0.0, 100.0) : tps;
      if (effTps <= 18.0) {
        instAccel = 100.0;
      } else if (effTps <= 32.0) {
        instAccel = 100.0 - ((effTps - 18.0) / 14.0) * 32.0;
      } else if (effTps <= 52.0) {
        instAccel = 68.0 - ((effTps - 32.0) / 20.0) * 44.0;
      } else {
        instAccel = 24.0 - (((effTps - 52.0) / 23.0).clamp(0.0, 1.0)) * 24.0;
      }
      if (windowedDTpsDt > 18.0) {
        instAccel -= ((windowedDTpsDt - 18.0) * 0.8).clamp(0.0, 35.0);
      }
    } else if (hasObd) {
      if (load <= 35.0) {
        instAccel = 100.0;
      } else if (load <= 65.0) {
        instAccel = 100.0 - ((load - 35.0) / 30.0) * 45.0;
      } else {
        instAccel = 55.0 - (((load - 65.0) / 35.0).clamp(0.0, 1.0)) * 45.0;
      }
    } else {
      if (accelKmhPerSec <= 3.5) {
        instAccel = 100.0;
      } else if (accelKmhPerSec <= 8.0) {
        instAccel = 100.0 - ((accelKmhPerSec - 3.5) / 4.5) * 50.0;
      } else {
        instAccel =
            50.0 - (((accelKmhPerSec - 8.0) / 6.0).clamp(0.0, 1.0)) * 45.0;
      }
    }

    // Penalizaciones universales (incluye pantallas sin IMU)
    if (accelKmhPerSec > 5.0) {
      instAccel -= ((accelKmhPerSec - 5.0) * 6.0).clamp(0.0, 50.0);
    }
    if (hasObd && load > 55.0) {
      instAccel -= ((load - 55.0) * 0.9).clamp(0.0, 35.0);
    }
    if (hasObd && windowedDRpmDt > 450.0) {
      instAccel -= ((windowedDRpmDt - 450.0) * 0.04).clamp(0.0, 25.0);
    }
    instAccel = instAccel.clamp(0.0, 100.0);
    final isHeavyThrottle = instAccel < 55.0;

    // 2. Cambio de marcha (35%)
    double instGear;
    EcoShiftAdvice nextShiftAdvice;
    if (hasObd) {
      final lugging = !isClutchTransient &&
          gear >= 3 &&
          rpm < 1350.0 &&
          ((hasLiveTps && tpsAboveIdle > 22.0) || load > 58.0);
      if (isClutchTransient) {
        _steadyUpshiftEligibleSec = 0.0;
        _steadyUpshiftLatched = false;
        instGear = 88.0;
        nextShiftAdvice = EcoShiftAdvice.idle;
      } else {
        if (gear >= 1 && gear <= 4) {
          if (lugging) {
            instGear = 40.0;
          } else if (rpm <= 2300.0) {
            instGear = 100.0;
          } else if (rpm <= 2850.0) {
            instGear = 100.0 - ((rpm - 2300.0) / 550.0) * 32.0;
          } else if (rpm <= 3700.0) {
            instGear = 68.0 - ((rpm - 2850.0) / 850.0) * 48.0;
          } else {
            instGear =
                20.0 - (((rpm - 3700.0) / 2000.0).clamp(0.0, 1.0)) * 20.0;
          }
        } else if (gear == 5) {
          if (rpm <= 3100.0) {
            instGear = 100.0;
          } else if (rpm <= 3800.0) {
            instGear = 100.0 - ((rpm - 3100.0) / 700.0) * 38.0;
          } else {
            instGear =
                62.0 - (((rpm - 3800.0) / 1800.0).clamp(0.0, 1.0)) * 44.0;
          }
        } else {
          instGear = isCoasting ? 85.0 : (rpm <= 2300.0 ? 85.0 : 35.0);
        }

        if (gear != _lastGearForUpshift) {
          _steadyUpshiftEligibleSec = 0.0;
          _steadyUpshiftLatched = false;
          _lastGearForUpshift = gear;
        }

        if (!isCoasting &&
            !lugging &&
            gear >= 1 &&
            gear <= 4 &&
            effectiveSpeed >= 15.0) {
          const ratios = <double>[8.3, 13.7, 19.3, 24.8, 31.8];
          final projectedNextRpm = rpm * (ratios[gear - 1] / ratios[gear]);
          final steadyEligible = rpm >= 2180.0 &&
              projectedNextRpm >= (gear == 1 ? 1500.0 : 1650.0) &&
              windowedDRpmDt.abs() <= 160.0 &&
              windowedDvDt.abs() <= 2.0 &&
              (!hasLiveTps || tpsAboveIdle <= 28.0) &&
              (load <= 0.1 || load <= 52.0);
          if (steadyEligible) {
            _steadyUpshiftEligibleSec += dtSec;
            if (_steadyUpshiftEligibleSec >= 2.0) {
              _steadyUpshiftLatched = true;
            }
          } else if (rpm < 2000.0 ||
              projectedNextRpm < 1500.0 ||
              (hasLiveTps && tpsAboveIdle > 38.0) ||
              load > 62.0) {
            _steadyUpshiftEligibleSec = 0.0;
            _steadyUpshiftLatched = false;
          } else {
            _steadyUpshiftEligibleSec =
                math.max(0.0, _steadyUpshiftEligibleSec - dtSec * 0.5);
          }
        } else {
          _steadyUpshiftEligibleSec = 0.0;
          _steadyUpshiftLatched = false;
        }

        if (isCoasting) {
          nextShiftAdvice = EcoShiftAdvice.coasting;
        } else if (lugging) {
          nextShiftAdvice = EcoShiftAdvice.shiftDown;
        } else if (gear >= 1 &&
            gear <= 4 &&
            effectiveSpeed >= 15.0 &&
            (rpm >= 2500.0 || _steadyUpshiftLatched)) {
          nextShiftAdvice = EcoShiftAdvice.shiftUp;
        } else {
          nextShiftAdvice = EcoShiftAdvice.optimal;
        }
      }
    } else {
      instGear = isCoasting ? 92.0 : (accelKmhPerSec > 8.0 ? 60.0 : 85.0);
      nextShiftAdvice =
          isCoasting ? EcoShiftAdvice.coasting : EcoShiftAdvice.optimal;
    }
    instGear = instGear.clamp(0.0, 100.0);

    // 3. Anticipación (30%) - primero evalúa frenado; la inercia no oculta frenadas tardías
    double instAntic;
    if (decelKmhPerSec >= 10.5) {
      instAntic = 5.0;
    } else if (decelKmhPerSec >= 6.5) {
      instAntic = 55.0 - ((decelKmhPerSec - 6.5) / 4.0) * 50.0;
    } else if (decelKmhPerSec >= 4.2) {
      instAntic = 82.0 - ((decelKmhPerSec - 4.2) / 2.3) * 27.0;
    } else if (isCoasting) {
      instAntic = 100.0;
    } else {
      instAntic = 86.0;
    }

    if (decelKmhPerSec >= 4.5 &&
        _lastActiveThrottleAt != null &&
        ts.difference(_lastActiveThrottleAt!).inMilliseconds <= 2500) {
      instAntic -= 25.0;
    }
    if (hasHwImu && latG.abs() > 0.25) {
      instAntic -= ((latG.abs() - 0.25) * 80.0).clamp(0.0, 25.0);
    }
    instAntic = instAntic.clamp(0.0, 100.0);
    final isHardBraking = decelKmhPerSec >= 6.0;

    final activeAccelNow = (hasLiveTps && tpsAboveIdle > 14.0) ||
        windowedDvDt > 3.5 ||
        load > 55.0;
    if (activeAccelNow) {
      _lastActiveThrottleAt = ts;
    }

    // Acumulados por pilar con ventana móvil y mayor peso a eventos agresivos
    final accUpdated = _accumulateWeighted(
      _weightedAccel,
      _accelWeightSec,
      instAccel,
      dtSec * _eventWeight(instAccel),
    );
    _weightedAccel = accUpdated.sum;
    _accelWeightSec = accUpdated.weight;

    final gearUpdated = _accumulateWeighted(
      _weightedGear,
      _gearWeightSec,
      instGear,
      dtSec * _eventWeight(instGear),
    );
    _weightedGear = gearUpdated.sum;
    _gearWeightSec = gearUpdated.weight;

    final antUpdated = _accumulateWeighted(
      _weightedAnticipation,
      _anticWeightSec,
      instAntic,
      dtSec * _eventWeight(instAntic),
    );
    _weightedAnticipation = antUpdated.sum;
    _anticWeightSec = antUpdated.weight;

    _activeDrivingSec += dtSec;

    final avgAccel = (_weightedAccel / _accelWeightSec).clamp(0.0, 100.0);
    final avgGear = (_weightedGear / _gearWeightSec).clamp(0.0, 100.0);
    final avgAntic =
        (_weightedAnticipation / _anticWeightSec).clamp(0.0, 100.0);
    final overall =
        (avgAccel * 0.35 + avgGear * 0.35 + avgAntic * 0.30).clamp(0.0, 100.0);

    final smoothInstAccel = (state.hasSamples
            ? state.instantAccelerationScore * 0.50 + instAccel * 0.50
            : instAccel)
        .clamp(0.0, 100.0);
    final smoothInstGear = (state.hasSamples
            ? state.instantGearShiftScore * 0.50 + instGear * 0.50
            : instGear)
        .clamp(0.0, 100.0);
    final smoothInstAntic = (state.hasSamples
            ? state.instantAnticipationScore * 0.50 + instAntic * 0.50
            : instAntic)
        .clamp(0.0, 100.0);

    final instCombined =
        (instAccel * 0.35 + instGear * 0.35 + instAntic * 0.30).clamp(
      0.0,
      100.0,
    );
    final nextRatio =
        (state.instantaneousEcoRatio * 0.55 + (instCombined / 100.0) * 0.45)
            .clamp(0.0, 1.0);
    final nextEcoZoneSec =
        state.ecoZoneSec + (instCombined >= 72.0 ? dtSec : 0.0);

    final EcoCoachTip nextTip;
    if (isHardBraking || instAntic <= 55.0) {
      nextTip = EcoCoachTip.smoothBraking;
    } else if (isCoasting) {
      nextTip = EcoCoachTip.coastingNoFuel;
    } else if (nextShiftAdvice == EcoShiftAdvice.shiftDown) {
      nextTip = EcoCoachTip.shiftDownLug;
    } else if (nextShiftAdvice == EcoShiftAdvice.shiftUp) {
      nextTip = EcoCoachTip.shiftUpEarly;
    } else if (isHeavyThrottle) {
      nextTip = EcoCoachTip.easeThrottle;
    } else if (hasObd && coolantTempC > 0 && coolantTempC < coldThresholdC) {
      nextTip = EcoCoachTip.warmUpEngine;
    } else {
      nextTip = EcoCoachTip.greatEcoPace;
    }

    state = state.copyWith(
      overallScore: overall,
      accelerationScore: avgAccel,
      gearShiftScore: avgGear,
      anticipationScore: avgAntic,
      instantAccelerationScore: smoothInstAccel,
      instantGearShiftScore: smoothInstGear,
      instantAnticipationScore: smoothInstAntic,
      instantaneousEcoRatio: nextRatio,
      coastingDistanceKm: nextCoastingKm,
      totalTripDistanceKm: nextTotalDistKm,
      activeDrivingSec: _activeDrivingSec,
      ecoZoneSec: nextEcoZoneSec,
      liveGear: gear,
      liveRpm: rpm,
      liveThrottleTps: tps,
      liveEngineLoad: load,
      liveSpeedKmh: effectiveSpeed,
      liveAccelKmhPerSec: windowedDvDt,
      isDrivingNow: true,
      isCoastingNow: isCoasting,
      isHeavyThrottleNow: isHeavyThrottle,
      isHardBrakingNow: isHardBraking,
      hasLiveTps: hasLiveTps,
      shiftAdvice: nextShiftAdvice,
      currentTip: nextTip,
      activeSourceLabel: sourceLabel,
    );
  }

  void resetEcoSession() {
    _lastSampleAt = null;
    _lastActiveThrottleAt = null;
    _weightedAccel = 0.0;
    _accelWeightSec = 0.0;
    _weightedGear = 0.0;
    _gearWeightSec = 0.0;
    _weightedAnticipation = 0.0;
    _anticWeightSec = 0.0;
    _activeDrivingSec = 0.0;
    _idleClosedTps = null;
    _hasSeenNonZeroTps = false;
    _coastingStreakSec = 0.0;
    _gearTracker.reset();
    _steadyUpshiftEligibleSec = 0.0;
    _steadyUpshiftLatched = false;
    _lastGearForUpshift = 0;
    _speedHistory.clear();
    _rpmHistory.clear();
    _tpsHistory.clear();
    state = const DrivingEcoState();
  }
}

final drivingEcoProvider =
    NotifierProvider<DrivingEcoNotifier, DrivingEcoState>(
  DrivingEcoNotifier.new,
);
