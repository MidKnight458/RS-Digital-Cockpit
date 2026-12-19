import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../map_track/map_providers.dart';
import '../../sensors/g_force_sensor_service.dart';
import '../../settings/models/app_settings_models.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../telemetry/models/obd_telemetry_frame.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/elm327_service.dart';

/// Estadísticas ponderadas por tiempo de una métrica OBD durante el viaje actual.
class MetricTripStats {
  final double weightedSum;
  final double totalTimeSec;
  final double min;
  final double max;
  final int samples;

  const MetricTripStats({
    this.weightedSum = 0.0,
    this.totalTimeSec = 0.0,
    this.min = 0.0,
    this.max = 0.0,
    this.samples = 0,
  });

  double get average => totalTimeSec > 0 ? weightedSum / totalTimeSec : 0.0;

  MetricTripStats accumulate(double value, double dtSec) {
    if (!value.isFinite) return this;
    final safeDt = dtSec.clamp(0.05, 2.0);
    if (samples == 0) {
      return MetricTripStats(
        weightedSum: value * safeDt,
        totalTimeSec: safeDt,
        min: value,
        max: value,
        samples: 1,
      );
    }
    return MetricTripStats(
      weightedSum: weightedSum + (value * safeDt),
      totalTimeSec: totalTimeSec + safeDt,
      min: math.min(min, value),
      max: math.max(max, value),
      samples: samples + 1,
    );
  }
}

/// Estadísticas ponderadas por tiempo para un eje de fuerza G en la sesión de viaje.
class GAxisTripStats {
  final double weightedSum;
  final double weightedAbsSum;
  final double totalTimeSec;
  final double min;
  final double max;
  final double peakAbs;
  final int samples;

  const GAxisTripStats({
    this.weightedSum = 0.0,
    this.weightedAbsSum = 0.0,
    this.totalTimeSec = 0.0,
    this.min = 0.0,
    this.max = 0.0,
    this.peakAbs = 0.0,
    this.samples = 0,
  });

  double get average => totalTimeSec > 0 ? weightedSum / totalTimeSec : 0.0;
  double get averageAbs =>
      totalTimeSec > 0 ? weightedAbsSum / totalTimeSec : 0.0;

  GAxisTripStats accumulate(double value, double dtSec) {
    if (!value.isFinite) return this;
    final safeDt = dtSec.clamp(0.02, 0.5);
    final absVal = value.abs();
    if (samples == 0) {
      return GAxisTripStats(
        weightedSum: value * safeDt,
        weightedAbsSum: absVal * safeDt,
        totalTimeSec: safeDt,
        min: value,
        max: value,
        peakAbs: absVal,
        samples: 1,
      );
    }
    return GAxisTripStats(
      weightedSum: weightedSum + (value * safeDt),
      weightedAbsSum: weightedAbsSum + (absVal * safeDt),
      totalTimeSec: totalTimeSec + safeDt,
      min: math.min(min, value),
      max: math.max(max, value),
      peakAbs: math.max(peakAbs, absVal),
      samples: samples + 1,
    );
  }
}

/// Estado global compartido del viaje actual (Vehicle + Race Monitor + G Forces).
class TripSessionState {
  final DateTime startedAt;
  final int elapsedSec;
  final Map<String, MetricTripStats> vehicleStats;
  final GAxisTripStats forwardG;
  final GAxisTripStats lateralG;
  final GAxisTripStats verticalG;
  final double peakHorizontalG;

  const TripSessionState({
    required this.startedAt,
    this.elapsedSec = 0,
    this.vehicleStats = const <String, MetricTripStats>{},
    this.forwardG = const GAxisTripStats(),
    this.lateralG = const GAxisTripStats(),
    this.verticalG = const GAxisTripStats(),
    this.peakHorizontalG = 0.0,
  });

  factory TripSessionState.initial({DateTime? now}) => TripSessionState(
        startedAt: now ?? DateTime.now(),
      );

  String get formattedDuration {
    final safe = elapsedSec < 0 ? 0 : elapsedSec;
    final totalMin = safe ~/ 60;
    final hours = totalMin ~/ 60;
    final mins = totalMin % 60;
    final secs = safe % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  TripSessionState copyWith({
    DateTime? startedAt,
    int? elapsedSec,
    Map<String, MetricTripStats>? vehicleStats,
    GAxisTripStats? forwardG,
    GAxisTripStats? lateralG,
    GAxisTripStats? verticalG,
    double? peakHorizontalG,
  }) {
    return TripSessionState(
      startedAt: startedAt ?? this.startedAt,
      elapsedSec: elapsedSec ?? this.elapsedSec,
      vehicleStats: vehicleStats ?? this.vehicleStats,
      forwardG: forwardG ?? this.forwardG,
      lateralG: lateralG ?? this.lateralG,
      verticalG: verticalG ?? this.verticalG,
      peakHorizontalG: peakHorizontalG ?? this.peakHorizontalG,
    );
  }
}

/// Controlador único de estadísticas de viaje (acumula aunque cambies de pestaña
/// y reinicia automáticamente tras suspensión prolongada o motor apagado).
class TripSessionNotifier extends Notifier<TripSessionState> {
  static const Duration kSleepInactivityResetDuration = Duration(minutes: 15);
  static const Duration kEngineOffResetDuration = Duration(minutes: 10);

  Timer? _clockTimer;
  DateTime _lastTickWallTime = DateTime.now();
  DateTime? _lastPausedAt;
  DateTime? _lastActiveDriveAt;
  DateTime? _ecuOffSince;
  bool _wasEcuReady = false;
  DateTime? _lastVehicleSampleAt;
  DateTime? _lastGSampleAt;
  DateTime? _lastNonZeroObdSpeedAt;
  DateTime? _lastGpsSpeedSampleAt;

  @override
  TripSessionState build() {
    _lastTickWallTime = DateTime.now();
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      if (now.difference(_lastTickWallTime) >= kSleepInactivityResetDuration) {
        resetTrip(now: now);
        return;
      }
      _lastTickWallTime = now;
      final elapsed = now.difference(state.startedAt).inSeconds;
      if (elapsed != state.elapsedSec && elapsed >= 0) {
        state = state.copyWith(elapsedSec: elapsed);
      }
    });

    ref.listen<ObdLinkStatus>(
      obdConnectionModeProvider.select((s) => s.linkStatus),
      (_, next) => onObdLinkStatusChanged(next),
    );

    ref.listen<AsyncValue<ObdTelemetryFrame>>(obdTelemetryStreamProvider,
        (_, next) {
      final frame = next.valueOrNull;
      if (frame != null) {
        ingestVehicleSample(frame);
      }
    });

    ref.listen<TrackMapTelemetryState>(trackMapTelemetryProvider, (_, next) {
      if (next.hasRealGpsFix) {
        ingestGpsSpeedKmh(
          (next.currentSpeedMps * 3.6).clamp(0.0, 320.0),
        );
      }
    });

    ref.listen<GForceTelemetryState>(gForceSensorProvider, (_, next) {
      ingestGSample(next);
    });

    ref.onDispose(() {
      _clockTimer?.cancel();
      _clockTimer = null;
    });

    return TripSessionState.initial(now: _lastTickWallTime);
  }

  void onAppPaused({DateTime? now}) {
    _lastPausedAt = now ?? DateTime.now();
  }

  void onAppResumed({DateTime? now}) {
    final ts = now ?? DateTime.now();
    final pausedRef = _lastPausedAt ?? _lastTickWallTime;
    final longPause = ts.difference(pausedRef) >= kSleepInactivityResetDuration;
    final longIdle = _lastActiveDriveAt != null &&
        ts.difference(_lastActiveDriveAt!) >= kSleepInactivityResetDuration;
    _lastPausedAt = null;
    _lastTickWallTime = ts;
    if (longPause || longIdle) {
      resetTrip(now: ts);
    }
  }

  void onObdLinkStatusChanged(ObdLinkStatus status, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    if (status == ObdLinkStatus.connectedEcuReady) {
      if (!_wasEcuReady &&
          _ecuOffSince != null &&
          ts.difference(_ecuOffSince!) >= kEngineOffResetDuration) {
        resetTrip(now: ts);
      }
      _wasEcuReady = true;
      _ecuOffSince = null;
    } else if (_wasEcuReady) {
      _wasEcuReady = false;
      _ecuOffSince = ts;
    }
  }

  void ingestVehicleSample(
    ObdTelemetryFrame frame, {
    DateTime? now,
    SpeedSourceMode? speedSourceOverride,
  }) {
    if (!frame.isSimulator &&
        frame.rpm <= 0.0 &&
        frame.batteryVolts <= 0.0 &&
        frame.speedKmh <= 0) {
      return;
    }
    final mode =
        speedSourceOverride ?? ref.read(appSettingsProvider).speedSourceMode;
    final useObdSpeed = frame.isSimulator || mode == SpeedSourceMode.obd;
    final ts = now ?? frame.timestamp;
    final hasRealActivity =
        frame.rpm > 400.0 || (useObdSpeed && frame.speedKmh >= 5);
    if (hasRealActivity) {
      if (_lastActiveDriveAt != null &&
          ts.difference(_lastActiveDriveAt!) >= kSleepInactivityResetDuration) {
        resetTrip(now: ts);
      }
      _lastActiveDriveAt = ts;
    }
    final dtSec = _lastVehicleSampleAt == null
        ? 0.5
        : ts.difference(_lastVehicleSampleAt!).inMilliseconds / 1000.0;
    if (dtSec < 0) return;
    _lastVehicleSampleAt = ts;

    final nextMap = Map<String, MetricTripStats>.from(state.vehicleStats);
    void acc(String key, double val) {
      nextMap[key] = (nextMap[key] ?? const MetricTripStats()).accumulate(
        val,
        dtSec,
      );
    }

    if (useObdSpeed) {
      if (frame.speedKmh > 0) {
        _lastNonZeroObdSpeedAt = ts;
        acc('speedKmh', frame.speedKmh.toDouble());
      } else if (_lastGpsSpeedSampleAt == null ||
          ts.difference(_lastGpsSpeedSampleAt!).inSeconds >= 3) {
        acc('speedKmh', 0.0);
      }
    }
    acc('rpm', frame.rpm);
    acc('throttleTps', frame.throttleTps);
    acc('coolantTempC', frame.coolantTempC);
    acc('intakeAirTempC', frame.intakeAirTempC);
    acc('intakeMapKpa', frame.intakeMapKpa.toDouble());
    acc('engineLoad', frame.engineLoad);
    acc('timingAdvance', frame.timingAdvance);
    if (frame.batteryVolts > 0.0) {
      acc('batteryVolts', frame.batteryVolts);
    }

    state = state.copyWith(
      vehicleStats: Map<String, MetricTripStats>.unmodifiable(nextMap),
    );
  }

  /// Complementa la estadística de velocidad de viaje con GPS cuando la ECU
  /// no reporta el PID `010D` (p. ej. Sirius 34 / vehículos sin señal VSS OBD).
  void ingestGpsSpeedKmh(
    double speedKmh, {
    DateTime? now,
    SpeedSourceMode? speedSourceOverride,
  }) {
    if (!speedKmh.isFinite || speedKmh < 0) return;
    final mode =
        speedSourceOverride ?? ref.read(appSettingsProvider).speedSourceMode;
    final ts = now ?? DateTime.now();
    if (speedKmh >= 5.0) {
      if (_lastActiveDriveAt != null &&
          ts.difference(_lastActiveDriveAt!) >= kSleepInactivityResetDuration) {
        resetTrip(now: ts);
      }
      _lastActiveDriveAt = ts;
    }
    if (mode == SpeedSourceMode.obd &&
        (_wasEcuReady ||
            (_lastNonZeroObdSpeedAt != null &&
                ts.difference(_lastNonZeroObdSpeedAt!).inSeconds < 3))) {
      return;
    }
    final dtSec = _lastGpsSpeedSampleAt == null
        ? 0.5
        : ts.difference(_lastGpsSpeedSampleAt!).inMilliseconds / 1000.0;
    if (dtSec < 0) return;
    _lastGpsSpeedSampleAt = ts;

    final nextMap = Map<String, MetricTripStats>.from(state.vehicleStats);
    nextMap['speedKmh'] =
        (nextMap['speedKmh'] ?? const MetricTripStats()).accumulate(
      speedKmh.clamp(0.0, 320.0),
      dtSec,
    );
    state = state.copyWith(
      vehicleStats: Map<String, MetricTripStats>.unmodifiable(nextMap),
    );
  }

  void ingestGSample(GForceTelemetryState gState, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    final dtSec = _lastGSampleAt == null
        ? 0.08
        : ts.difference(_lastGSampleAt!).inMilliseconds / 1000.0;
    if (dtSec < 0) return;
    _lastGSampleAt = ts;

    final nextPeak = math.max(state.peakHorizontalG, gState.resultantG);
    state = state.copyWith(
      forwardG: state.forwardG.accumulate(gState.longitudinalG, dtSec),
      lateralG: state.lateralG.accumulate(gState.lateralG, dtSec),
      verticalG: state.verticalG.accumulate(gState.verticalG, dtSec),
      peakHorizontalG: nextPeak,
    );
  }

  void resetTrip({DateTime? now}) {
    final ts = now ?? DateTime.now();
    _lastTickWallTime = ts;
    _lastPausedAt = null;
    _lastActiveDriveAt = null;
    _ecuOffSince = null;
    _lastVehicleSampleAt = null;
    _lastGSampleAt = null;
    _lastNonZeroObdSpeedAt = null;
    _lastGpsSpeedSampleAt = null;
    state = TripSessionState.initial(now: ts);
  }
}

final tripSessionProvider =
    NotifierProvider<TripSessionNotifier, TripSessionState>(
  TripSessionNotifier.new,
);
