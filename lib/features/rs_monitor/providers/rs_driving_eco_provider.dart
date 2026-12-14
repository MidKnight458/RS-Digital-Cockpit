import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../map_track/map_providers.dart';
import '../../sensors/g_force_sensor_service.dart';
import '../../telemetry/models/obd_telemetry_frame.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/elm327_service.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import 'rs_trip_session_provider.dart';

/// Sugerencia de cambio de marcha del **Gear Shift Indicator (GSI)** en **Driving Eco²**.
enum EcoShiftAdvice {
  idle,
  optimal,
  shiftUp,
  shiftDown,
  coasting;

  String localizedShortLabel(AppL10n l10n) => switch (this) {
        EcoShiftAdvice.idle => l10n.pick('ESPERA', 'IDLE'),
        EcoShiftAdvice.optimal => l10n.pick('ÓPTIMO', 'OPTIMAL'),
        EcoShiftAdvice.shiftUp => l10n.pick('SUBIR ↑', 'SHIFT ↑'),
        EcoShiftAdvice.shiftDown => l10n.pick('BAJAR ↓', 'SHIFT ↓'),
        EcoShiftAdvice.coasting => l10n.pick('INERCIA', 'COAST'),
      };
}

/// Consejo contextual de conducción ecológica basado en **Renault Driving Eco²**.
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
            'ESPERANDO CONDUCCIÓN ACTIVA',
            'WAITING FOR ACTIVE DRIVE',
          ),
        EcoCoachTip.coastingNoFuel => l10n.pick(
            'INERCIA SIN CONSUMO (CORTE DFCO)',
            'ZERO-FUEL COASTING (DFCO)',
          ),
        EcoCoachTip.shiftUpEarly => l10n.pick(
            'CAMBIA A UNA MARCHA SUPERIOR',
            'SHIFT UP EARLIER',
          ),
        EcoCoachTip.shiftDownLug => l10n.pick(
            'REDUCE MARCHA PARA EVITAR AHOGO',
            'DOWNSHIFT TO AVOID LUGGING',
          ),
        EcoCoachTip.easeThrottle => l10n.pick(
            'DOSIFICA EL ACELERADOR CON SUAVIDAD',
            'EASE THROTTLE INPUT',
          ),
        EcoCoachTip.smoothBraking => l10n.pick(
            'ANTICIPA Y FRENA PROGRESIVAMENTE',
            'ANTICIPATE & BRAKE SMOOTHLY',
          ),
        EcoCoachTip.warmUpEngine => l10n.pick(
            'MOTOR FRÍO · ACELERACIÓN SUAVE',
            'COLD ENGINE · GENTLE THROTTLE',
          ),
        EcoCoachTip.greatEcoPace => l10n.pick(
            'RITMO DRIVING ECO² ÓPTIMO',
            'OPTIMAL DRIVING ECO² PACE',
          ),
      };

  String localizedHint(AppL10n l10n) => switch (this) {
        EcoCoachTip.waitingForDrive => l10n.pick(
            'Inicia la marcha (≥ 5 km/h) para evaluar Aceleración, Cambio y Anticipación.',
            'Start driving (≥ 5 km/h) to score Acceleration, Gear Shift and Anticipation.',
          ),
        EcoCoachTip.coastingNoFuel => l10n.pick(
            'Con marcha engranada y sin pisar el acelerador los inyectores cortan combustible (0 L/100km).',
            'Coasting in gear with zero throttle cuts fuel injection completely (0 L/100km).',
          ),
        EcoCoachTip.shiftUpEarly => l10n.pick(
            'Sube de marcha antes de 2,600 RPM en zona urbana para reducir fricción y consumo.',
            'Shift up before 2,600 RPM in cruise to cut friction and fuel consumption.',
          ),
        EcoCoachTip.shiftDownLug => l10n.pick(
            'Motor bajo de vueltas con alta carga; baja una marcha para trabajar en par eficiente.',
            'High engine load at very low RPM; downshift to keep the engine in its sweet spot.',
          ),
        EcoCoachTip.easeThrottle => l10n.pick(
            'Evita aperturas de mariposa > 45% y pisotones rápidos al ganar velocidad.',
            'Avoid throttle openings > 45% and sudden pedal spikes while accelerating.',
          ),
        EcoCoachTip.smoothBraking => l10n.pick(
            'Suelta el acelerador antes de curvas o semáforos para aprovechar la inercia del vehículo.',
            'Lift off earlier before corners or stops to coast instead of scrubbing energy on brakes.',
          ),
        EcoCoachTip.warmUpEngine => l10n.pick(
            'Mientras el refrigerante alcanza temperatura operativa, mantén RPM bajas y carga moderada.',
            'Until coolant reaches operating temperature, keep RPM low and throttle moderate.',
          ),
        EcoCoachTip.greatEcoPace => l10n.pick(
            'Excelente equilibrio entre marcha larga, pedal progresivo y anticipación al tráfico.',
            'Great balance of tall gearing, progressive throttle and traffic anticipation.',
          ),
      };
}

/// Estado inmutable del entrenador **Renault Driving Eco²**.
@immutable
class DrivingEcoState {
  final double overallScore;
  final double accelerationScore;
  final double gearShiftScore;
  final double anticipationScore;
  final double instantaneousEcoRatio;
  final double coastingDistanceKm;
  final double totalTripDistanceKm;
  final double activeDrivingSec;
  final double ecoZoneSec;
  final int liveGear;
  final double liveRpm;
  final double liveThrottleTps;
  final double liveSpeedKmh;
  final EcoShiftAdvice shiftAdvice;
  final EcoCoachTip currentTip;
  final String activeSourceLabel;

  const DrivingEcoState({
    this.overallScore = 100.0,
    this.accelerationScore = 100.0,
    this.gearShiftScore = 100.0,
    this.anticipationScore = 100.0,
    this.instantaneousEcoRatio = 1.0,
    this.coastingDistanceKm = 0.0,
    this.totalTripDistanceKm = 0.0,
    this.activeDrivingSec = 0.0,
    this.ecoZoneSec = 0.0,
    this.liveGear = 0,
    this.liveRpm = 0.0,
    this.liveThrottleTps = 0.0,
    this.liveSpeedKmh = 0.0,
    this.shiftAdvice = EcoShiftAdvice.idle,
    this.currentTip = EcoCoachTip.waitingForDrive,
    this.activeSourceLabel = 'GPS+IMU',
  });

  bool get hasSamples => activeDrivingSec >= 1.0;

  double get ecoTimePercent => activeDrivingSec > 0
      ? (ecoZoneSec / activeDrivingSec * 100.0).clamp(0.0, 100.0)
      : 0.0;

  int get ecoLeaves => leavesForScore(overallScore);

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
    double? instantaneousEcoRatio,
    double? coastingDistanceKm,
    double? totalTripDistanceKm,
    double? activeDrivingSec,
    double? ecoZoneSec,
    int? liveGear,
    double? liveRpm,
    double? liveThrottleTps,
    double? liveSpeedKmh,
    EcoShiftAdvice? shiftAdvice,
    EcoCoachTip? currentTip,
    String? activeSourceLabel,
  }) {
    return DrivingEcoState(
      overallScore: overallScore ?? this.overallScore,
      accelerationScore: accelerationScore ?? this.accelerationScore,
      gearShiftScore: gearShiftScore ?? this.gearShiftScore,
      anticipationScore: anticipationScore ?? this.anticipationScore,
      instantaneousEcoRatio:
          instantaneousEcoRatio ?? this.instantaneousEcoRatio,
      coastingDistanceKm: coastingDistanceKm ?? this.coastingDistanceKm,
      totalTripDistanceKm: totalTripDistanceKm ?? this.totalTripDistanceKm,
      activeDrivingSec: activeDrivingSec ?? this.activeDrivingSec,
      ecoZoneSec: ecoZoneSec ?? this.ecoZoneSec,
      liveGear: liveGear ?? this.liveGear,
      liveRpm: liveRpm ?? this.liveRpm,
      liveThrottleTps: liveThrottleTps ?? this.liveThrottleTps,
      liveSpeedKmh: liveSpeedKmh ?? this.liveSpeedKmh,
      shiftAdvice: shiftAdvice ?? this.shiftAdvice,
      currentTip: currentTip ?? this.currentTip,
      activeSourceLabel: activeSourceLabel ?? this.activeSourceLabel,
    );
  }
}

/// Controlador de **Renault Driving Eco²**:
/// Evalúa en tiempo real los 3 pilares oficiales (Aceleración 35%, Cambio de marcha 35%,
/// Anticipación 30%) junto con distancia sin consumo (inercia DFCO) y sugerencia de marcha.
class DrivingEcoNotifier extends Notifier<DrivingEcoState> {
  DateTime? _lastSampleAt;
  DateTime _lastGForceTriggerAt = DateTime.fromMillisecondsSinceEpoch(0);
  double _weightedAccel = 0.0;
  double _weightedGear = 0.0;
  double _weightedAnticipation = 0.0;
  double _totalWeightSec = 0.0;
  double? _prevTps;
  double? _prevSpeedKmh;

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

    ingestTelemetrySample(
      frame: frame,
      obdActive: obdActive,
      gpsSpeedKmh: gpsSpeedKmh,
      gState: gState,
      coldThresholdC: coldThreshold,
    );
  }

  /// Evalúa e integra una muestra de telemetría (método determinista apto para pruebas unitarias).
  void ingestTelemetrySample({
    required ObdTelemetryFrame? frame,
    required bool obdActive,
    double? gpsSpeedKmh,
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
    final dtSec = rawDtSec.clamp(0.05, 1.5);
    _lastSampleAt = ts;

    final f = frame;
    final hasObd = obdActive && f != null;
    final rpm = hasObd ? f.rpm : 0.0;
    final tps = hasObd ? f.throttleTps : 0.0;
    final coolantTempC = hasObd ? f.coolantTempC : 0.0;

    final effectiveSpeed = (hasObd && f.speedKmh > 0)
        ? f.speedKmh.toDouble()
        : (gpsSpeedKmh ?? (hasObd ? f.speedKmh.toDouble() : 0.0));

    final int gear;
    if (hasObd) {
      if (f.estimatedGear > 0) {
        gear = f.estimatedGear;
      } else if (rpm > 400.0 && effectiveSpeed >= 5.0) {
        gear =
            Sirius34KwpParser.estimateGearJc5129(rpm, effectiveSpeed.round());
      } else {
        gear = 0;
      }
    } else {
      gear = 0;
    }

    final sourceLabel = hasObd ? (f.isSimulator ? 'SIM' : 'OBD2') : 'GPS+IMU';

    final lonG = gState?.longitudinalG ?? 0.0;
    final latG = gState?.lateralG ?? 0.0;

    final isDriving = effectiveSpeed >= 5.0 || (hasObd && rpm >= 1200.0);

    if (!isDriving) {
      if (rawDtSec > 3.0) {
        _prevTps = null;
        _prevSpeedKmh = null;
      } else {
        _prevTps = hasObd ? tps : null;
        _prevSpeedKmh = effectiveSpeed;
      }
      state = state.copyWith(
        liveGear: gear,
        liveRpm: rpm,
        liveThrottleTps: tps,
        liveSpeedKmh: effectiveSpeed,
        shiftAdvice: EcoShiftAdvice.idle,
        currentTip:
            state.hasSamples ? state.currentTip : EcoCoachTip.waitingForDrive,
        activeSourceLabel: sourceLabel,
      );
      return;
    }

    final dvDt = _prevSpeedKmh != null && rawDtSec <= 3.0
        ? (effectiveSpeed - _prevSpeedKmh!) / dtSec
        : 0.0;
    final dTpsDt = hasObd && _prevTps != null && rawDtSec <= 3.0
        ? (tps - _prevTps!) / dtSec
        : 0.0;

    _prevTps = hasObd ? tps : null;
    _prevSpeedKmh = effectiveSpeed;

    // Inercia / Sin consumo (DFCO)
    final isCoasting = effectiveSpeed >= 12.0 &&
        (hasObd
            ? (tps <= 11.0 && rpm >= 1250.0)
            : (lonG <= -0.02 && lonG >= -0.22));
    final distKmDelta = effectiveSpeed * dtSec / 3600.0;
    final nextTotalDistKm = state.totalTripDistanceKm + distKmDelta;
    final nextCoastingKm =
        state.coastingDistanceKm + (isCoasting ? distKmDelta : 0.0);

    // 1. Aceleración (35%)
    double instAccel;
    if (hasObd) {
      if (tps <= 22.0) {
        instAccel = 100.0;
      } else if (tps <= 45.0) {
        instAccel = 100.0 - ((tps - 22.0) / 23.0) * 28.0;
      } else if (tps <= 70.0) {
        instAccel = 72.0 - ((tps - 45.0) / 25.0) * 37.0;
      } else {
        instAccel = 35.0 - (((tps - 70.0) / 30.0).clamp(0.0, 1.0)) * 30.0;
      }
      if (dTpsDt > 40.0) {
        instAccel -= ((dTpsDt - 40.0) * 0.5).clamp(0.0, 25.0);
      }
      if (lonG > 0.28) {
        instAccel -= ((lonG - 0.28) * 100.0).clamp(0.0, 25.0);
      }
    } else {
      if (lonG <= 0.12) {
        instAccel = 100.0;
      } else if (lonG <= 0.28) {
        instAccel = 100.0 - ((lonG - 0.12) / 0.16) * 35.0;
      } else {
        instAccel = 65.0 - (((lonG - 0.28) / 0.25).clamp(0.0, 1.0)) * 50.0;
      }
      if (dvDt > 8.0) {
        instAccel -= ((dvDt - 8.0) * 4.0).clamp(0.0, 30.0);
      }
    }
    instAccel = instAccel.clamp(0.0, 100.0);

    // 2. Cambio de marcha (35%)
    double instGear;
    EcoShiftAdvice nextShiftAdvice;
    if (hasObd) {
      final lugging = gear >= 3 && rpm < 1300.0 && tps > 35.0;
      if (gear >= 1 && gear <= 4) {
        if (lugging) {
          instGear = 55.0;
        } else if (rpm <= 2600.0) {
          instGear = 100.0;
        } else if (rpm <= 3200.0) {
          instGear = 100.0 - ((rpm - 2600.0) / 600.0) * 25.0;
        } else if (rpm <= 4200.0) {
          instGear = 75.0 - ((rpm - 3200.0) / 1000.0) * 40.0;
        } else {
          instGear = 35.0 - (((rpm - 4200.0) / 2300.0).clamp(0.0, 1.0)) * 30.0;
        }
      } else if (gear == 5) {
        if (rpm < 3400.0) {
          instGear = 100.0;
        } else if (rpm <= 4200.0) {
          instGear = 80.0;
        } else {
          instGear = 50.0;
        }
      } else {
        instGear = isCoasting ? 85.0 : (rpm <= 2500.0 ? 90.0 : 40.0);
      }

      if (isCoasting) {
        nextShiftAdvice = EcoShiftAdvice.coasting;
      } else if (gear >= 3 && rpm < 1350.0 && tps > 35.0) {
        nextShiftAdvice = EcoShiftAdvice.shiftDown;
      } else if (gear >= 1 &&
          gear <= 4 &&
          rpm >= 2700.0 &&
          effectiveSpeed >= 15.0) {
        nextShiftAdvice = EcoShiftAdvice.shiftUp;
      } else {
        nextShiftAdvice = EcoShiftAdvice.optimal;
      }
    } else {
      instGear = isCoasting ? 92.0 : 85.0;
      nextShiftAdvice =
          isCoasting ? EcoShiftAdvice.coasting : EcoShiftAdvice.optimal;
    }
    instGear = instGear.clamp(0.0, 100.0);

    // 3. Anticipación (30%)
    double instAntic;
    if (isCoasting) {
      instAntic = 100.0;
    } else if (lonG < -0.38 || dvDt < -14.0) {
      instAntic = 20.0;
    } else if (lonG < -0.22 || dvDt < -8.0) {
      instAntic = 55.0;
    } else if (lonG <= -0.05) {
      instAntic = 88.0;
    } else {
      instAntic = 95.0;
    }
    if (latG.abs() > 0.35) {
      instAntic -= 15.0;
    }
    instAntic = instAntic.clamp(0.0, 100.0);

    // Acumulados ponderados por tiempo
    _weightedAccel += instAccel * dtSec;
    _weightedGear += instGear * dtSec;
    _weightedAnticipation += instAntic * dtSec;
    _totalWeightSec += dtSec;

    final avgAccel = (_weightedAccel / _totalWeightSec).clamp(0.0, 100.0);
    final avgGear = (_weightedGear / _totalWeightSec).clamp(0.0, 100.0);
    final avgAntic =
        (_weightedAnticipation / _totalWeightSec).clamp(0.0, 100.0);
    final overall =
        (avgAccel * 0.35 + avgGear * 0.35 + avgAntic * 0.30).clamp(0.0, 100.0);

    final instCombined =
        (instAccel * 0.35 + instGear * 0.35 + instAntic * 0.30).clamp(
      0.0,
      100.0,
    );
    final nextRatio =
        (state.instantaneousEcoRatio * 0.75 + (instCombined / 100.0) * 0.25)
            .clamp(0.0, 1.0);
    final nextEcoZoneSec =
        state.ecoZoneSec + (instCombined >= 70.0 ? dtSec : 0.0);

    final EcoCoachTip nextTip;
    if (isCoasting) {
      nextTip = EcoCoachTip.coastingNoFuel;
    } else if (nextShiftAdvice == EcoShiftAdvice.shiftDown) {
      nextTip = EcoCoachTip.shiftDownLug;
    } else if (nextShiftAdvice == EcoShiftAdvice.shiftUp) {
      nextTip = EcoCoachTip.shiftUpEarly;
    } else if (instAntic <= 55.0) {
      nextTip = EcoCoachTip.smoothBraking;
    } else if (instAccel < 65.0) {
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
      instantaneousEcoRatio: nextRatio,
      coastingDistanceKm: nextCoastingKm,
      totalTripDistanceKm: nextTotalDistKm,
      activeDrivingSec: _totalWeightSec,
      ecoZoneSec: nextEcoZoneSec,
      liveGear: gear,
      liveRpm: rpm,
      liveThrottleTps: tps,
      liveSpeedKmh: effectiveSpeed,
      shiftAdvice: nextShiftAdvice,
      currentTip: nextTip,
      activeSourceLabel: sourceLabel,
    );
  }

  void resetEcoSession() {
    _lastSampleAt = null;
    _weightedAccel = 0.0;
    _weightedGear = 0.0;
    _weightedAnticipation = 0.0;
    _totalWeightSec = 0.0;
    _prevTps = null;
    _prevSpeedKmh = null;
    state = const DrivingEcoState();
  }
}

final drivingEcoProvider =
    NotifierProvider<DrivingEcoNotifier, DrivingEcoState>(
  DrivingEcoNotifier.new,
);
