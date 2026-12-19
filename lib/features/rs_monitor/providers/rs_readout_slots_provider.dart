import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../map_track/map_providers.dart';
import '../../sensors/g_force_sensor_service.dart';
import '../../settings/models/app_settings_models.dart';
import '../../telemetry/models/obd_telemetry_frame.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/providers/vehicle_speed_provider.dart';
import '../../telemetry/services/elm327_service.dart';
import 'rs_trip_session_provider.dart';

/// Catálogo completo de métricas asignables a cualquier tarjeta mediante hold de 3s.
enum RsMetricId {
  speedKmh('speedKmh', 'Velocidad', 'Speed', 'OBD / Motor', 'OBD / Engine',
      'KM/H', 0, 0.0, 220.0, true, false),
  rpm('rpm', 'Motor (RPM)', 'Engine (RPM)', 'OBD / Motor', 'OBD / Engine',
      'RPM', 0, 0.0, 7500.0, true, false),
  throttleTps('throttleTps', 'Acelerador (TPS)', 'Throttle (TPS)',
      'OBD / Motor', 'OBD / Engine', '%', 0, 0.0, 100.0, true, false),
  coolantTempC('coolantTempC', 'Refrigerante', 'Coolant', 'OBD / Motor',
      'OBD / Engine', '°C', 0, -20.0, 130.0, true, false),
  intakeAirTempC('intakeAirTempC', 'Aire Admisión', 'Intake Air', 'OBD / Motor',
      'OBD / Engine', '°C', 0, -20.0, 90.0, true, false),
  intakeMapKpa('intakeMapKpa', 'Presión MAP', 'MAP Pressure', 'OBD / Motor',
      'OBD / Engine', 'kPa', 0, 0.0, 120.0, true, false),
  engineLoad('engineLoad', 'Carga Motor', 'Engine Load', 'OBD / Motor',
      'OBD / Engine', '%', 0, 0.0, 100.0, true, false),
  timingAdvance('timingAdvance', 'Avance Encendido', 'Ignition Advance',
      'OBD / Motor', 'OBD / Engine', '°', 1, -20.0, 60.0, true, false),
  batteryVolts('batteryVolts', 'Voltaje Batería', 'Battery Voltage',
      'OBD / Motor', 'OBD / Engine', 'V', 1, 9.0, 16.0, true, true),
  gear('gear', 'Marcha', 'Gear', 'Transmisión', 'Drivetrain', 'JC5', 0, 0.0,
      5.0, true, false),
  forwardG('forwardG', 'Fuerza G Frontal', 'Forward G', 'Movimiento', 'Motion',
      'G', 2, -1.5, 1.5, false, false),
  lateralG('lateralG', 'Fuerza G Lateral', 'Lateral G', 'Movimiento', 'Motion',
      'G', 2, -1.5, 1.5, false, false),
  verticalG('verticalG', 'Fuerza G Vertical', 'Vertical G', 'Movimiento',
      'Motion', 'G', 2, -1.5, 1.5, false, false),
  horizontalG('horizontalG', 'G Horizontal', 'Horizontal G', 'Movimiento',
      'Motion', 'G', 2, 0.0, 2.0, false, false),
  peakG('peakG', 'Pico G Máximo', 'Peak G', 'Movimiento', 'Motion', 'G', 2, 0.0,
      2.0, false, false),
  zeroToThirty('zeroToThirty', '0–30 km/h', '0–30 km/h', 'Rendimiento',
      'Performance', 'S · EST', 2, 0.0, 10.0, false, false),
  zeroToSixty('zeroToSixty', '0–60 km/h', '0–60 km/h', 'Rendimiento',
      'Performance', 'S · EST', 2, 0.0, 20.0, false, false),
  zeroToHundred('zeroToHundred', '0–100 km/h', '0–100 km/h', 'Rendimiento',
      'Performance', 'S · EST', 2, 0.0, 35.0, false, false),
  eighthMile('eighthMile', '⅛ Milla (201 m)', '⅛ Mile (201 m)', 'Rendimiento',
      'Performance', 'S · EST', 2, 0.0, 30.0, false, false),
  quarterMile('quarterMile', '¼ Milla (402 m)', '¼ Mile (402 m)', 'Rendimiento',
      'Performance', 'S · EST', 2, 0.0, 40.0, false, false),
  tripAvgSpeed('tripAvgSpeed', 'Vel. Promedio', 'Average Speed', 'Viaje',
      'Trip', 'KM/H', 0, 0.0, 220.0, false, false),
  tripTopSpeed('tripTopSpeed', 'Vel. Máxima', 'Top Speed', 'Viaje', 'Trip',
      'KM/H', 0, 0.0, 250.0, false, false),
  lapCurrent('lapCurrent', 'Vuelta Actual', 'Current Lap', 'Pista', 'Laps',
      'M:SS', 0, 0.0, 600.0, false, false),
  lapLast('lapLast', 'Última Vuelta', 'Last Lap', 'Pista', 'Laps', 'M:SS', 0,
      0.0, 600.0, false, false),
  lapBest('lapBest', 'Mejor Vuelta', 'Best Lap', 'Pista', 'Laps', 'M:SS', 0,
      0.0, 600.0, false, false);

  final String id;
  final String labelEs;
  final String labelEn;
  final String groupEs;
  final String groupEn;
  final String unit;
  final int digits;
  final double minScale;
  final double maxScale;
  final bool isObdSignal;
  final bool preferMinPeak;

  const RsMetricId(
    this.id,
    this.labelEs,
    this.labelEn,
    this.groupEs,
    this.groupEn,
    this.unit,
    this.digits,
    this.minScale,
    this.maxScale,
    this.isObdSignal,
    this.preferMinPeak,
  );

  String localizedLabel(AppL10n l10n) => l10n.pick(labelEs, labelEn);
  String localizedGroup(AppL10n l10n) => l10n.pick(groupEs, groupEn);

  static RsMetricId? tryFromId(String? raw) {
    if (raw == null) return null;
    for (final metric in RsMetricId.values) {
      if (metric.id == raw || metric.name == raw) return metric;
    }
    return null;
  }
}

/// Lectura formateada lista para pintar en cualquier tarjeta o barra R.S. Monitor.
class RsEvaluatedMetric {
  final RsMetricId id;
  final String valueText;
  final String unitText;
  final double? numericValue;
  final double? tripAverage;
  final double? tripPeak;
  final bool available;
  final String sourceLabel;

  const RsEvaluatedMetric({
    required this.id,
    required this.valueText,
    required this.unitText,
    required this.numericValue,
    required this.tripAverage,
    required this.tripPeak,
    required this.available,
    required this.sourceLabel,
  });
}

class RsMetricCatalog {
  const RsMetricCatalog._();

  static String formatSeconds(double seconds) {
    if (!seconds.isFinite || seconds < 0) return '--';
    return formatDuration(Duration(milliseconds: (seconds * 1000).round()));
  }

  static String formatDuration(Duration d) {
    final totalTenths = (d.inMilliseconds / 100).floor().clamp(0, 359999);
    final mins = totalTenths ~/ 600;
    final secs = (totalTenths ~/ 10) % 60;
    final tenths = totalTenths % 10;
    return '$mins:${secs.toString().padLeft(2, '0')}.$tenths';
  }

  static RsEvaluatedMetric evaluate({
    required RsMetricId metric,
    required ObdTelemetryFrame? frame,
    required bool obdActive,
    bool isUsbTransport = false,
    SpeedSourceMode speedSourceMode = SpeedSourceMode.obd,
    required GForceTelemetryState gState,
    required ZeroToHundredSprintState sprint,
    required TripSessionState trip,
    required TrackMapTelemetryState track,
    required AppL10n l10n,
  }) {
    final f = frame;
    final liveSignal = obdActive && f != null;
    final tripStat = trip.vehicleStats[metric.id];
    final obdSourceText = f?.isSimulator == true
        ? l10n.pick('SIMULADOR F4R', 'F4R SIMULATOR')
        : (isUsbTransport ? 'USB OBD2' : 'BLUETOOTH OBD2');
    final gpsSpeedKmh = track.hasRealGpsFix
        ? (track.currentSpeedMps * 3.6).clamp(0.0, 320.0)
        : null;
    final resolvedSpeed = resolveVehicleSpeed(
      sourceMode: speedSourceMode,
      frame: f,
      obdActive: obdActive,
      gpsSpeedKmh: gpsSpeedKmh,
    );
    final effectiveSpeedKmh = resolvedSpeed.speedKmh;

    String numText(double? v, int digits) =>
        v != null && v.isFinite ? v.toStringAsFixed(digits) : '--';

    switch (metric) {
      case RsMetricId.speedKmh:
        final speedSource = resolvedSpeed.localizedSourceLabel(
          l10n,
          isUsbTransport: isUsbTransport,
        );
        return RsEvaluatedMetric(
          id: metric,
          valueText: numText(effectiveSpeedKmh, 0),
          unitText: metric.unit,
          numericValue: effectiveSpeedKmh,
          tripAverage: tripStat?.samples != null && tripStat!.samples > 0
              ? tripStat.average
              : null,
          tripPeak: tripStat?.samples != null && tripStat!.samples > 0
              ? tripStat.max
              : null,
          available: resolvedSpeed.hasSignal,
          sourceLabel: speedSource,
        );
      case RsMetricId.rpm:
        final val = liveSignal ? f.rpm : null;
        return _signalEval(
            metric, val, liveSignal, tripStat, obdSourceText, l10n);
      case RsMetricId.throttleTps:
        final val = liveSignal ? f.throttleTps : null;
        return _signalEval(
            metric, val, liveSignal, tripStat, obdSourceText, l10n);
      case RsMetricId.coolantTempC:
        final val = liveSignal ? f.coolantTempC : null;
        return _signalEval(
            metric, val, liveSignal, tripStat, obdSourceText, l10n);
      case RsMetricId.intakeAirTempC:
        final val = liveSignal ? f.intakeAirTempC : null;
        return _signalEval(
            metric, val, liveSignal, tripStat, obdSourceText, l10n);
      case RsMetricId.intakeMapKpa:
        final val = liveSignal ? f.intakeMapKpa.toDouble() : null;
        return _signalEval(
            metric, val, liveSignal, tripStat, obdSourceText, l10n);
      case RsMetricId.engineLoad:
        final val = liveSignal ? f.engineLoad : null;
        return _signalEval(
            metric, val, liveSignal, tripStat, obdSourceText, l10n);
      case RsMetricId.timingAdvance:
        final val = liveSignal ? f.timingAdvance : null;
        return _signalEval(
            metric, val, liveSignal, tripStat, obdSourceText, l10n);
      case RsMetricId.batteryVolts:
        final val = liveSignal && f.batteryVolts > 0 ? f.batteryVolts : null;
        return _signalEval(
          metric,
          val,
          liveSignal,
          tripStat,
          obdSourceText,
          l10n,
          useMinPeak: true,
        );
      case RsMetricId.gear:
        final speedForGear = effectiveSpeedKmh?.round() ?? 0;
        final useGpsGear =
            speedSourceMode == SpeedSourceMode.gps && f?.isSimulator != true;
        final g = liveSignal
            ? (useGpsGear
                ? Sirius34KwpParser.estimateGearJc5129(f.rpm, speedForGear)
                : (f.estimatedGear > 0
                    ? f.estimatedGear
                    : Sirius34KwpParser.estimateGearJc5129(
                        f.rpm, speedForGear)))
            : 0;
        return RsEvaluatedMetric(
          id: metric,
          valueText: g > 0 ? '$g' : (liveSignal ? 'N' : '--'),
          unitText: 'JC5',
          numericValue: g > 0 ? g.toDouble() : null,
          tripAverage: null,
          tripPeak: null,
          available: liveSignal,
          sourceLabel:
              liveSignal ? 'JC5-129' : l10n.pick('SIN SEÑAL', 'NO SIGNAL'),
        );
      case RsMetricId.forwardG:
        return RsEvaluatedMetric(
          id: metric,
          valueText: gState.longitudinalG.toStringAsFixed(2),
          unitText: 'G',
          numericValue: gState.longitudinalG,
          tripAverage: trip.forwardG.samples > 0 ? trip.forwardG.average : null,
          tripPeak: trip.forwardG.samples > 0 ? trip.forwardG.peakAbs : null,
          available: gState.usingHardwareSensor || liveSignal,
          sourceLabel: 'IMU',
        );
      case RsMetricId.lateralG:
        return RsEvaluatedMetric(
          id: metric,
          valueText: gState.lateralG.toStringAsFixed(2),
          unitText: 'G',
          numericValue: gState.lateralG,
          tripAverage: trip.lateralG.samples > 0 ? trip.lateralG.average : null,
          tripPeak: trip.lateralG.samples > 0 ? trip.lateralG.peakAbs : null,
          available: gState.usingHardwareSensor || liveSignal,
          sourceLabel: 'IMU',
        );
      case RsMetricId.verticalG:
        return RsEvaluatedMetric(
          id: metric,
          valueText: gState.verticalG.toStringAsFixed(2),
          unitText: 'G',
          numericValue: gState.verticalG,
          tripAverage:
              trip.verticalG.samples > 0 ? trip.verticalG.average : null,
          tripPeak: trip.verticalG.samples > 0 ? trip.verticalG.peakAbs : null,
          available: gState.usingHardwareSensor || liveSignal,
          sourceLabel: 'IMU',
        );
      case RsMetricId.horizontalG:
        final r = gState.resultantG;
        return RsEvaluatedMetric(
          id: metric,
          valueText: r.toStringAsFixed(2),
          unitText: 'G',
          numericValue: r,
          tripAverage: null,
          tripPeak: trip.peakHorizontalG > 0 ? trip.peakHorizontalG : null,
          available: gState.usingHardwareSensor || liveSignal,
          sourceLabel: 'IMU',
        );
      case RsMetricId.peakG:
        final pk = trip.peakHorizontalG > gState.peakG
            ? trip.peakHorizontalG
            : gState.peakG;
        return RsEvaluatedMetric(
          id: metric,
          valueText: pk.toStringAsFixed(2),
          unitText: 'G',
          numericValue: pk,
          tripAverage: null,
          tripPeak: pk,
          available: pk > 0,
          sourceLabel: l10n.pick('SESIÓN', 'TRIP'),
        );
      case RsMetricId.zeroToThirty:
        final t = sprint.zeroToThirtySec;
        return RsEvaluatedMetric(
          id: metric,
          valueText: t != null ? t.toStringAsFixed(2) : '--',
          unitText: metric.unit,
          numericValue: t,
          tripAverage: null,
          tripPeak: null,
          available: t != null,
          sourceLabel: sprint.usingObdSpeed ? 'OBD2' : 'GPS',
        );
      case RsMetricId.zeroToSixty:
        final t = sprint.zeroToSixtySec;
        return RsEvaluatedMetric(
          id: metric,
          valueText: t != null ? t.toStringAsFixed(2) : '--',
          unitText: metric.unit,
          numericValue: t,
          tripAverage: null,
          tripPeak: null,
          available: t != null,
          sourceLabel: sprint.usingObdSpeed ? 'OBD2' : 'GPS',
        );
      case RsMetricId.zeroToHundred:
        final t = sprint.lastCompletedSec ?? sprint.bestZeroToHundredSec;
        return RsEvaluatedMetric(
          id: metric,
          valueText: t != null ? t.toStringAsFixed(2) : '--',
          unitText: metric.unit,
          numericValue: t,
          tripAverage: null,
          tripPeak: sprint.bestZeroToHundredSec,
          available: t != null,
          sourceLabel: sprint.usingObdSpeed ? 'OBD2' : 'GPS',
        );
      case RsMetricId.eighthMile:
        final t = sprint.eighthMileSec;
        return RsEvaluatedMetric(
          id: metric,
          valueText: t != null ? t.toStringAsFixed(2) : '--',
          unitText: metric.unit,
          numericValue: t,
          tripAverage: null,
          tripPeak: null,
          available: t != null,
          sourceLabel: '201 M',
        );
      case RsMetricId.quarterMile:
        final t = sprint.quarterMileSec;
        return RsEvaluatedMetric(
          id: metric,
          valueText: t != null ? t.toStringAsFixed(2) : '--',
          unitText: metric.unit,
          numericValue: t,
          tripAverage: null,
          tripPeak: null,
          available: t != null,
          sourceLabel: '402 M',
        );
      case RsMetricId.tripAvgSpeed:
        final s = trip.vehicleStats['speedKmh'];
        final has = s != null && s.samples > 0;
        return RsEvaluatedMetric(
          id: metric,
          valueText: has ? s.average.toStringAsFixed(0) : '--',
          unitText: 'KM/H · ${l10n.pick('VIAJE', 'TRIP')}',
          numericValue: has ? s.average : null,
          tripAverage: has ? s.average : null,
          tripPeak: has ? s.max : null,
          available: has,
          sourceLabel: l10n.pick('VIAJE', 'TRIP'),
        );
      case RsMetricId.tripTopSpeed:
        final s = trip.vehicleStats['speedKmh'];
        final has = s != null && s.samples > 0;
        return RsEvaluatedMetric(
          id: metric,
          valueText: has ? s.max.toStringAsFixed(0) : '--',
          unitText: 'KM/H · ${l10n.pick('VIAJE', 'TRIP')}',
          numericValue: has ? s.max : null,
          tripAverage: has ? s.average : null,
          tripPeak: has ? s.max : null,
          available: has,
          sourceLabel: l10n.pick('VIAJE', 'TRIP'),
        );
      case RsMetricId.lapCurrent:
        return RsEvaluatedMetric(
          id: metric,
          valueText: track.isLapSessionActive || track.currentLapElapsedSec > 0
              ? formatSeconds(track.currentLapElapsedSec)
              : '--',
          unitText: 'M:SS',
          numericValue: track.currentLapElapsedSec,
          tripAverage: null,
          tripPeak: null,
          available: track.isLapSessionActive,
          sourceLabel: 'TRACK',
        );
      case RsMetricId.lapLast:
        final last = track.completedLaps.isNotEmpty
            ? track.completedLaps.last.durationSec
            : null;
        return RsEvaluatedMetric(
          id: metric,
          valueText: last != null ? formatSeconds(last) : '--',
          unitText: 'M:SS',
          numericValue: last,
          tripAverage: null,
          tripPeak: null,
          available: last != null,
          sourceLabel: 'TRACK',
        );
      case RsMetricId.lapBest:
        final best = track.bestLapSec;
        return RsEvaluatedMetric(
          id: metric,
          valueText: best != null ? formatSeconds(best) : '--',
          unitText: 'M:SS',
          numericValue: best,
          tripAverage: null,
          tripPeak: null,
          available: best != null,
          sourceLabel: 'TRACK',
        );
    }
  }

  static RsEvaluatedMetric _signalEval(
    RsMetricId metric,
    double? value,
    bool available,
    MetricTripStats? tripStat,
    String sourceLabel,
    AppL10n l10n, {
    bool useMinPeak = false,
  }) {
    final hasTrip = tripStat != null && tripStat.samples > 0;
    return RsEvaluatedMetric(
      id: metric,
      valueText: value != null ? value.toStringAsFixed(metric.digits) : '--',
      unitText: metric.unit,
      numericValue: value,
      tripAverage: hasTrip ? tripStat.average : null,
      tripPeak: hasTrip ? (useMinPeak ? tripStat.min : tripStat.max) : null,
      available: available,
      sourceLabel:
          available ? sourceLabel : l10n.pick('SIN SEÑAL', 'NO SIGNAL'),
    );
  }
}

/// Controlador de asignaciones personalizadas por ranura (Hold de 3 segundos en modo R.S.).
class RsReadoutSlotsNotifier extends Notifier<Map<String, RsMetricId>> {
  static const String _prefSlotsKey = 'rs_monitor_slot_overrides_v1';

  @override
  Map<String, RsMetricId> build() {
    _loadSaved();
    return const <String, RsMetricId>{};
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefSlotsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final parsed = <String, RsMetricId>{};
      for (final entry in decoded.entries) {
        final metric = RsMetricId.tryFromId(entry.value?.toString());
        if (metric != null) {
          parsed[entry.key.toString()] = metric;
        }
      }
      state = Map<String, RsMetricId>.unmodifiable(parsed);
    } catch (_) {}
  }

  RsMetricId resolveSlot(String slotId, RsMetricId defaultMetric) {
    return state[slotId] ?? defaultMetric;
  }

  Future<void> setSlot(String slotId, RsMetricId? metric) async {
    final next = Map<String, RsMetricId>.from(state);
    if (metric == null) {
      next.remove(slotId);
    } else {
      next[slotId] = metric;
    }
    state = Map<String, RsMetricId>.unmodifiable(next);
    await _persist(next);
  }

  Future<void> resetSlot(String slotId) => setSlot(slotId, null);

  Future<void> _persist(Map<String, RsMetricId> map) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonMap = <String, String>{
        for (final entry in map.entries) entry.key: entry.value.id,
      };
      await prefs.setString(_prefSlotsKey, jsonEncode(jsonMap));
    } catch (_) {}
  }
}

final rsReadoutSlotsProvider =
    NotifierProvider<RsReadoutSlotsNotifier, Map<String, RsMetricId>>(
  RsReadoutSlotsNotifier.new,
);
