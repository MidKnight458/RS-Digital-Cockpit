import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../map_track/map_providers.dart';
import '../../settings/models/app_settings_models.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../models/obd_telemetry_frame.dart';
import '../services/elm327_service.dart';
import 'telemetry_providers.dart';

/// Resultado unificado de la velocidad del vehículo según [SpeedSourceMode].
class ResolvedVehicleSpeed {
  final double? speedKmh;
  final bool isObd;
  final bool isGps;
  final bool isSimulator;
  final SpeedSourceMode configuredSource;

  const ResolvedVehicleSpeed({
    required this.speedKmh,
    required this.isObd,
    required this.isGps,
    required this.isSimulator,
    required this.configuredSource,
  });

  bool get hasSignal => speedKmh != null;

  double get safeSpeedKmh => (speedKmh ?? 0.0).clamp(0.0, 320.0);

  String localizedSourceLabel(
    AppL10n l10n, {
    bool isUsbTransport = false,
  }) {
    if (isSimulator) return l10n.pick('SIMULADOR F4R', 'F4R SIMULATOR');
    if (isObd) return isUsbTransport ? 'USB OBD2' : 'BLUETOOTH OBD2';
    if (isGps) return 'GPS';
    return l10n.pick('SIN SEÑAL', 'NO SIGNAL');
  }

  @override
  bool operator ==(Object other) {
    return other is ResolvedVehicleSpeed &&
        other.speedKmh == speedKmh &&
        other.isObd == isObd &&
        other.isGps == isGps &&
        other.isSimulator == isSimulator &&
        other.configuredSource == configuredSource;
  }

  @override
  int get hashCode =>
      Object.hash(speedKmh, isObd, isGps, isSimulator, configuredSource);
}

/// Función pura para resolver la velocidad autoritativa global entre OBD-II y GPS.
ResolvedVehicleSpeed resolveVehicleSpeed({
  required SpeedSourceMode sourceMode,
  required ObdTelemetryFrame? frame,
  required bool obdActive,
  required double? gpsSpeedKmh,
}) {
  if (obdActive && frame != null && frame.isSimulator) {
    return ResolvedVehicleSpeed(
      speedKmh: frame.speedKmh.toDouble().clamp(0.0, 320.0),
      isObd: true,
      isGps: false,
      isSimulator: true,
      configuredSource: sourceMode,
    );
  }

  final validGps = (gpsSpeedKmh != null && gpsSpeedKmh.isFinite)
      ? gpsSpeedKmh.clamp(0.0, 320.0)
      : null;

  if (sourceMode == SpeedSourceMode.gps) {
    if (validGps != null) {
      return ResolvedVehicleSpeed(
        speedKmh: validGps,
        isObd: false,
        isGps: true,
        isSimulator: false,
        configuredSource: sourceMode,
      );
    }
    return ResolvedVehicleSpeed(
      speedKmh: null,
      isObd: false,
      isGps: false,
      isSimulator: false,
      configuredSource: sourceMode,
    );
  }

  if (obdActive && frame != null) {
    if (frame.speedKmh > 0) {
      return ResolvedVehicleSpeed(
        speedKmh: frame.speedKmh.toDouble().clamp(0.0, 320.0),
        isObd: true,
        isGps: false,
        isSimulator: false,
        configuredSource: sourceMode,
      );
    }
    if (validGps != null) {
      return ResolvedVehicleSpeed(
        speedKmh: validGps,
        isObd: false,
        isGps: true,
        isSimulator: false,
        configuredSource: sourceMode,
      );
    }
    return ResolvedVehicleSpeed(
      speedKmh: 0.0,
      isObd: true,
      isGps: false,
      isSimulator: false,
      configuredSource: sourceMode,
    );
  }

  if (validGps != null) {
    return ResolvedVehicleSpeed(
      speedKmh: validGps,
      isObd: false,
      isGps: true,
      isSimulator: false,
      configuredSource: sourceMode,
    );
  }

  return ResolvedVehicleSpeed(
    speedKmh: null,
    isObd: false,
    isGps: false,
    isSimulator: false,
    configuredSource: sourceMode,
  );
}

/// Proveedor reactivo global de velocidad del vehículo.
final resolvedVehicleSpeedProvider = Provider<ResolvedVehicleSpeed>((ref) {
  final sourceMode = ref.watch(
    appSettingsProvider.select((s) => s.speedSourceMode),
  );
  final linkStatus = ref.watch(
    obdConnectionModeProvider.select((s) => s.linkStatus),
  );
  final frame = ref.watch(
    obdTelemetryStreamProvider.select((s) => s.valueOrNull),
  );
  final gps = ref.watch(
    trackMapTelemetryProvider.select(
      (s) => (hasFix: s.hasRealGpsFix, speedMps: s.currentSpeedMps),
    ),
  );
  final obdActive = frame != null &&
      (frame.isSimulator || linkStatus == ObdLinkStatus.connectedEcuReady);
  final gpsSpeedKmh =
      gps.hasFix ? (gps.speedMps * 3.6).clamp(0.0, 320.0) : null;

  return resolveVehicleSpeed(
    sourceMode: sourceMode,
    frame: frame,
    obdActive: obdActive,
    gpsSpeedKmh: gpsSpeedKmh,
  );
});
