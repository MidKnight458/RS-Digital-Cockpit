import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../settings/models/app_settings_models.dart';
import '../settings/providers/app_settings_provider.dart';
import '../telemetry/providers/telemetry_providers.dart';

/// Vector de Fuerzas G (Lateral X, Longitudinal Y, Vertical Z, Magnitud Resultante y Picos)
/// con calibración de punto cero en el ángulo actual del soporte en el auto.
class GForceTelemetryState {
  final double lateralG;
  final double longitudinalG;
  final double verticalG;
  final double yawRateDegSec;
  final double sampleRateHz;
  final double peakG;
  final List<({double x, double y})> trailPoints;
  final bool usingHardwareSensor;
  final bool isCalibrated;

  const GForceTelemetryState({
    this.lateralG = 0.0,
    this.longitudinalG = 0.0,
    this.verticalG = 0.0,
    this.yawRateDegSec = 0.0,
    this.sampleRateHz = 0.0,
    this.peakG = 0.0,
    this.trailPoints = const [],
    this.usingHardwareSensor = true,
    this.isCalibrated = false,
  });

  double get resultantG =>
      math.sqrt((lateralG * lateralG) + (longitudinalG * longitudinalG));

  GForceTelemetryState copyWith({
    double? lateralG,
    double? longitudinalG,
    double? verticalG,
    double? yawRateDegSec,
    double? sampleRateHz,
    double? peakG,
    List<({double x, double y})>? trailPoints,
    bool? usingHardwareSensor,
    bool? isCalibrated,
  }) {
    return GForceTelemetryState(
      lateralG: lateralG ?? this.lateralG,
      longitudinalG: longitudinalG ?? this.longitudinalG,
      verticalG: verticalG ?? this.verticalG,
      yawRateDegSec: yawRateDegSec ?? this.yawRateDegSec,
      sampleRateHz: sampleRateHz ?? this.sampleRateHz,
      peakG: peakG ?? this.peakG,
      trailPoints: trailPoints ?? this.trailPoints,
      usingHardwareSensor: usingHardwareSensor ?? this.usingHardwareSensor,
      isCalibrated: isCalibrated ?? this.isCalibrated,
    );
  }
}

/// Notifier de Sensores Inerciales IMU (Acelerómetro + Giroscopio) con Calibración de Cero.
class GForceSensorNotifier extends Notifier<GForceTelemetryState> {
  static const double _gravityMs2 = 9.80665;
  static const double _lowPassAlpha = 0.20;
  static const String _prefLatZeroKey = 'rs_gforce_zero_lat';
  static const String _prefLonZeroKey = 'rs_gforce_zero_lon';
  static const String _prefVertZeroKey = 'rs_gforce_zero_vert';

  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  Timer? _simFallbackTimer;

  double _lastRawLatG = 0.0;
  double _lastRawLonG = 0.0;
  double _lastRawVertG = 1.0;
  double _zeroOffsetLatG = 0.0;
  double _zeroOffsetLonG = 0.0;
  double _zeroOffsetVertG = 1.0;
  double _filteredLatG = 0.0;
  double _filteredLonG = 0.0;
  double _filteredVertG = 0.0;
  double _lastYawDegSec = 0.0;
  double _sampleHzEma = 0.0;
  DateTime? _lastHardwareEventAt;
  bool _hasHardwareEvents = false;
  bool _isVisibleActive = false;
  bool _performanceMode = false;
  DateTime _lastPublishAt = DateTime.fromMillisecondsSinceEpoch(0);
  double _lastPublishedLatG = 0.0;
  double _lastPublishedLonG = 0.0;
  double _lastPublishedVertG = 0.0;

  @override
  GForceTelemetryState build() {
    _loadSavedCalibration();
    _performanceMode = ref.read(appSettingsProvider).performanceMode;
    _updateActiveState(_computeVisibilityActive());

    ref.listen<CockpitSectionTab>(cockpitTabProvider, (_, __) {
      _updateActiveState(_computeVisibilityActive());
    });
    ref.listen<CockpitUiStyle>(cockpitUiStyleProvider, (_, __) {
      _updateActiveState(_computeVisibilityActive());
    });
    ref.listen<AppSettingsState>(appSettingsProvider, (_, next) {
      _performanceMode = next.performanceMode;
      _updateActiveState(_computeVisibilityActive());
    });

    ref.onDispose(_stopStreams);
    return const GForceTelemetryState();
  }

  bool _computeVisibilityActive() {
    final activeTab = ref.read(cockpitTabProvider);
    final uiStyle = ref.read(cockpitUiStyleProvider);
    if (uiStyle.isRetroRs &&
        (activeTab == CockpitSectionTab.cockpitHud ||
            activeTab == CockpitSectionTab.trackMapGps)) {
      return true;
    }
    final hasGForce = ref
        .read(appSettingsProvider)
        .cockpitLayout
        .containsCard(CockpitCardType.gForce);
    return activeTab == CockpitSectionTab.cockpitHud && hasGForce;
  }

  void _updateActiveState(bool nextActive) {
    if (nextActive == _isVisibleActive) return;
    _isVisibleActive = nextActive;
    if (nextActive) {
      _initHardwareImuStreams();
    } else {
      _stopStreams();
    }
  }

  void _stopStreams() {
    _accelSub?.cancel();
    _accelSub = null;
    _gyroSub?.cancel();
    _gyroSub = null;
    _simFallbackTimer?.cancel();
    _simFallbackTimer = null;
  }

  Future<void> _loadSavedCalibration() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLat = prefs.getDouble(_prefLatZeroKey);
      final savedLon = prefs.getDouble(_prefLonZeroKey);
      final savedVert = prefs.getDouble(_prefVertZeroKey);
      if (savedLat != null && savedLon != null) {
        _zeroOffsetLatG = savedLat;
        _zeroOffsetLonG = savedLon;
        if (savedVert != null) {
          _zeroOffsetVertG = savedVert;
        }
        state = state.copyWith(isCalibrated: true);
      }
    } catch (_) {}
  }

  void _initHardwareImuStreams() {
    _stopStreams();
    try {
      _accelSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.uiInterval,
      ).listen(
        (AccelerometerEvent event) {
          if (!_isVisibleActive) return;
          final now = DateTime.now();
          if (_lastHardwareEventAt != null) {
            final dtUs = now.difference(_lastHardwareEventAt!).inMicroseconds;
            if (dtUs > 1000) {
              final instHz = (1000000.0 / dtUs).clamp(1.0, 200.0);
              _sampleHzEma = _sampleHzEma == 0.0
                  ? instHz
                  : (_sampleHzEma * 0.85) + (instHz * 0.15);
            }
          }
          _lastHardwareEventAt = now;
          _hasHardwareEvents = true;
          _lastRawLatG = event.x / _gravityMs2;
          _lastRawLonG = event.z / _gravityMs2;
          _lastRawVertG = event.y / _gravityMs2;

          final calibratedLat =
              (_lastRawLatG - _zeroOffsetLatG).clamp(-1.8, 1.8);
          final calibratedLon =
              (_lastRawLonG - _zeroOffsetLonG).clamp(-1.8, 1.8);
          final calibratedVert =
              (_lastRawVertG - _zeroOffsetVertG).clamp(-1.8, 1.8);

          _filteredLatG =
              _filteredLatG + _lowPassAlpha * (calibratedLat - _filteredLatG);
          _filteredLonG =
              _filteredLonG + _lowPassAlpha * (calibratedLon - _filteredLonG);
          _filteredVertG = _filteredVertG +
              _lowPassAlpha * (calibratedVert - _filteredVertG);

          final deadzoneLat = _filteredLatG.abs() < 0.02 ? 0.0 : _filteredLatG;
          final deadzoneLon = _filteredLonG.abs() < 0.02 ? 0.0 : _filteredLonG;
          final deadzoneVert =
              _filteredVertG.abs() < 0.02 ? 0.0 : _filteredVertG;

          _publishVectorState(
            latG: deadzoneLat,
            lonG: deadzoneLon,
            vertG: deadzoneVert,
            hardwareActive: true,
          );
        },
        onError: (_) {},
      );

      _gyroSub = gyroscopeEventStream(
        samplingPeriod: SensorInterval.uiInterval,
      ).listen(
        (GyroscopeEvent event) {
          if (!_isVisibleActive) return;
          _lastYawDegSec = event.z * (180.0 / math.pi);
        },
        onError: (_) {},
      );
    } catch (_) {}

    // Solo sintetiza fuerzas G cuando el usuario activa el Modo Simulador (y la tarjeta está visible)
    _simFallbackTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (!_isVisibleActive) return;
      final adapterState = ref.read(obdConnectionModeProvider);
      if (adapterState.mode != ObdConnectionMode.trackSimulator &&
          _hasHardwareEvents) {
        return;
      }

      final obdAsync = ref.read(obdTelemetryStreamProvider);
      final frame = obdAsync.valueOrNull;
      if (frame == null || !frame.isSimulator) return;

      final t = DateTime.now().millisecondsSinceEpoch / 1000.0;
      final speedFactor = (frame.speedKmh / 180.0).clamp(0.15, 1.25);
      final simLatG =
          (math.sin(t * 0.95) * 1.12 * speedFactor).clamp(-1.45, 1.45);
      final simLonG =
          ((frame.throttleTps - 35.0) / 100.0 * 0.85).clamp(-1.25, 0.95);
      final simVertG =
          (math.sin(t * 2.4) * 0.08 * speedFactor).clamp(-0.5, 0.5);

      _sampleHzEma = 12.5;
      _publishVectorState(
        latG: simLatG,
        lonG: simLonG,
        vertG: simVertG,
        hardwareActive: false,
      );
    });
  }

  /// Establece el punto cero (0.00 G, 0.00 G, 0.00 G) en la lectura actual del acelerómetro
  Future<void> calibrateZeroAtCurrentReading() async {
    _zeroOffsetLatG = _lastRawLatG;
    _zeroOffsetLonG = _lastRawLonG;
    _zeroOffsetVertG = _lastRawVertG;
    _filteredLatG = 0.0;
    _filteredLonG = 0.0;
    _filteredVertG = 0.0;

    state = state.copyWith(
      lateralG: 0.0,
      longitudinalG: 0.0,
      verticalG: 0.0,
      peakG: 0.0,
      trailPoints: const [],
      isCalibrated: true,
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefLatZeroKey, _zeroOffsetLatG);
      await prefs.setDouble(_prefLonZeroKey, _zeroOffsetLonG);
      await prefs.setDouble(_prefVertZeroKey, _zeroOffsetVertG);
    } catch (_) {}
  }

  void _publishVectorState({
    required double latG,
    required double lonG,
    required double vertG,
    required bool hardwareActive,
  }) {
    final now = DateTime.now();
    final minIntervalMs = _performanceMode ? 66 : 50;
    if (now.difference(_lastPublishAt).inMilliseconds < minIntervalMs) {
      return;
    }

    final deltaLat = (latG - _lastPublishedLatG).abs();
    final deltaLon = (lonG - _lastPublishedLonG).abs();
    final deltaVert = (vertG - _lastPublishedVertG).abs();
    if (deltaLat < 0.015 &&
        deltaLon < 0.015 &&
        deltaVert < 0.025 &&
        state.usingHardwareSensor == hardwareActive) {
      return;
    }

    _lastPublishAt = now;
    _lastPublishedLatG = latG;
    _lastPublishedLonG = lonG;
    _lastPublishedVertG = vertG;

    final mag = math.sqrt((latG * latG) + (lonG * lonG));
    final nextPeak = mag > state.peakG ? mag : state.peakG;
    final updatedTrail = <({double x, double y})>[
      (x: latG, y: lonG),
      ...state.trailPoints.take(_performanceMode ? 10 : 18),
    ];

    state = state.copyWith(
      lateralG: double.parse(latG.toStringAsFixed(2)),
      longitudinalG: double.parse(lonG.toStringAsFixed(2)),
      verticalG: double.parse(vertG.toStringAsFixed(2)),
      yawRateDegSec: double.parse(_lastYawDegSec.toStringAsFixed(1)),
      sampleRateHz: double.parse(_sampleHzEma.toStringAsFixed(1)),
      peakG: double.parse(nextPeak.toStringAsFixed(2)),
      trailPoints: updatedTrail,
      usingHardwareSensor: hardwareActive,
    );
  }

  void resetPeakG() {
    state = state.copyWith(peakG: 0.0, trailPoints: const []);
  }
}

final gForceSensorProvider =
    NotifierProvider<GForceSensorNotifier, GForceTelemetryState>(
  GForceSensorNotifier.new,
);
