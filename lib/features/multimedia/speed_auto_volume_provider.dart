import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_l10n.dart';
import '../settings/models/app_settings_models.dart';
import '../settings/providers/app_settings_provider.dart';
import '../telemetry/providers/telemetry_providers.dart';
import '../telemetry/providers/vehicle_speed_provider.dart';
import 'multimedia_hub_screen.dart';

/// Resultado determinista de una evaluación del controlador GALA / SDVC.
class SpeedAutoVolumeDecision {
  final int stepDelta;
  final double smoothedSpeedKmh;
  final int appliedBoostSteps;
  final double targetBoostSteps;
  final bool manualOverrideDetected;

  const SpeedAutoVolumeDecision({
    required this.stepDelta,
    required this.smoothedSpeedKmh,
    required this.appliedBoostSteps,
    required this.targetBoostSteps,
    this.manualOverrideDetected = false,
  });
}

/// Controlador puro de volumen automático sensible a la velocidad (GALA / SDVC).
class SpeedAutoVolumeController {
  static const Duration kCooldown = Duration(milliseconds: 2500);
  static const Duration kManualGrace = Duration(seconds: 3);
  static const double kStepHysteresis = 0.65;
  static const double kSpeedSpanKmh = 80.0;
  static const double kMaxSafeVolumePercent = 0.96;

  double _smoothedSpeedKmh = 0.0;
  int _appliedBoostSteps = 0;
  double? _baseVolumePercent;
  DateTime? _lastAdjustAt;
  DateTime? _lastManualAt;
  int? _lastExpectedStep;
  DateTime? _lastEvalAt;

  double get smoothedSpeedKmh => _smoothedSpeedKmh;
  int get appliedBoostSteps => _appliedBoostSteps;
  double? get baseVolumePercent => _baseVolumePercent;

  void reset() {
    _smoothedSpeedKmh = 0.0;
    _appliedBoostSteps = 0;
    _baseVolumePercent = null;
    _lastAdjustAt = null;
    _lastManualAt = null;
    _lastExpectedStep = null;
    _lastEvalAt = null;
  }

  /// Registra un ajuste manual del usuario (slider, botones +/-, gestos o volante)
  /// recalculando el volumen base para nunca pelear contra el usuario.
  void onManualUserVolume({
    required int currentStep,
    required int maxStep,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    if (maxStep > 0) {
      if (currentStep < _appliedBoostSteps) {
        _appliedBoostSteps = currentStep.clamp(0, maxStep);
      }
      _baseVolumePercent =
          ((currentStep / maxStep) - (_appliedBoostSteps / maxStep))
              .clamp(0.0, 1.0);
    }
    _lastExpectedStep = currentStep;
    _lastManualAt = ts;
  }

  SpeedAutoVolumeDecision evaluate({
    required double speedKmh,
    required bool hasSpeedSignal,
    required SpeedAutoVolumeSettings settings,
    required int currentSystemStep,
    required int maxStep,
    required bool isMuted,
    required bool isAttenuated,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final dtSec = _lastEvalAt == null
        ? 1.0
        : (ts.difference(_lastEvalAt!).inMilliseconds / 1000.0)
            .clamp(0.05, 5.0);
    _lastEvalAt = ts;

    var manualOverride = false;
    if (_lastExpectedStep != null && currentSystemStep != _lastExpectedStep) {
      onManualUserVolume(
        currentStep: currentSystemStep,
        maxStep: maxStep,
        now: ts,
      );
      manualOverride = true;
    } else if (_baseVolumePercent == null && maxStep > 0) {
      _baseVolumePercent = (currentSystemStep / maxStep).clamp(0.0, 1.0);
      _lastExpectedStep = currentSystemStep;
    }

    if (!settings.enabled) {
      if (_appliedBoostSteps > 0 && !isMuted && !isAttenuated && maxStep > 0) {
        final inCooldown =
            _lastAdjustAt != null && ts.difference(_lastAdjustAt!) < kCooldown;
        if (!inCooldown) {
          _appliedBoostSteps = (_appliedBoostSteps - 1).clamp(0, maxStep);
          final nextStep = (currentSystemStep - 1).clamp(0, maxStep);
          _lastExpectedStep = nextStep;
          _lastAdjustAt = ts;
          return SpeedAutoVolumeDecision(
            stepDelta: -1,
            smoothedSpeedKmh: _smoothedSpeedKmh,
            appliedBoostSteps: _appliedBoostSteps,
            targetBoostSteps: 0.0,
            manualOverrideDetected: manualOverride,
          );
        }
      }
      return SpeedAutoVolumeDecision(
        stepDelta: 0,
        smoothedSpeedKmh: _smoothedSpeedKmh,
        appliedBoostSteps: _appliedBoostSteps,
        targetBoostSteps: 0.0,
        manualOverrideDetected: manualOverride,
      );
    }

    if (isMuted || isAttenuated || maxStep <= 0 || currentSystemStep <= 0) {
      return SpeedAutoVolumeDecision(
        stepDelta: 0,
        smoothedSpeedKmh: _smoothedSpeedKmh,
        appliedBoostSteps: _appliedBoostSteps,
        targetBoostSteps: _appliedBoostSteps.toDouble(),
        manualOverrideDetected: manualOverride,
      );
    }

    if (!hasSpeedSignal) {
      const tau = 4.0;
      final alpha = 1.0 - math.exp(-dtSec / tau);
      _smoothedSpeedKmh += (0.0 - _smoothedSpeedKmh) * alpha;
      if (_smoothedSpeedKmh < 0.5) {
        _smoothedSpeedKmh = 0.0;
      }
    } else {
      final safeSpeed = speedKmh.isFinite ? speedKmh.clamp(0.0, 320.0) : 0.0;
      final tau = safeSpeed < _smoothedSpeedKmh ? 1.5 : 2.5;
      final alpha = 1.0 - math.exp(-dtSec / tau);
      _smoothedSpeedKmh += (safeSpeed - _smoothedSpeedKmh) * alpha;
    }

    final t =
        ((_smoothedSpeedKmh - settings.activationSpeedKmh) / kSpeedSpanKmh)
            .clamp(0.0, 1.0);
    final rawBoostSteps = t > 0.0
        ? settings.sensitivity.maxBoostPercent * math.pow(t, 1.2) * maxStep
        : 0.0;

    final maxAllowedStep =
        (maxStep * kMaxSafeVolumePercent).floor().clamp(0, maxStep);
    final baseStep =
        (_baseVolumePercent ?? (currentSystemStep / maxStep)) * maxStep;
    final maxBoostFromBase =
        (maxAllowedStep - baseStep).clamp(0.0, maxStep.toDouble());
    final clampedRawBoost = rawBoostSteps.clamp(0.0, maxBoostFromBase);

    final inManualGrace =
        _lastManualAt != null && ts.difference(_lastManualAt!) < kManualGrace;
    final inCooldown =
        _lastAdjustAt != null && ts.difference(_lastAdjustAt!) < kCooldown;

    var delta = 0;
    if (!inManualGrace && !inCooldown) {
      final diff = clampedRawBoost - _appliedBoostSteps;
      if (diff >= kStepHysteresis && currentSystemStep < maxAllowedStep) {
        delta = 1;
      } else if (diff <= -kStepHysteresis &&
          _appliedBoostSteps > 0 &&
          currentSystemStep > 1) {
        delta = -1;
      }
    }

    if (delta != 0) {
      _appliedBoostSteps = (_appliedBoostSteps + delta).clamp(0, maxStep);
      _lastExpectedStep = (currentSystemStep + delta).clamp(0, maxStep);
      _lastAdjustAt = ts;
    }

    return SpeedAutoVolumeDecision(
      stepDelta: delta,
      smoothedSpeedKmh: _smoothedSpeedKmh,
      appliedBoostSteps: _appliedBoostSteps,
      targetBoostSteps: clampedRawBoost,
      manualOverrideDetected: manualOverride,
    );
  }
}

/// Estado observable del sistema global de volumen automático por velocidad (GALA).
class SpeedAutoVolumeLiveState {
  final bool enabled;
  final double smoothedSpeedKmh;
  final int appliedBoostSteps;
  final double boostPercent;
  final double baseVolumePercent;
  final String activeSourceLabel;

  const SpeedAutoVolumeLiveState({
    this.enabled = false,
    this.smoothedSpeedKmh = 0.0,
    this.appliedBoostSteps = 0,
    this.boostPercent = 0.0,
    this.baseVolumePercent = 0.0,
    this.activeSourceLabel = 'SIN SEÑAL',
  });

  bool get isBoosting => enabled && appliedBoostSteps > 0;

  SpeedAutoVolumeLiveState copyWith({
    bool? enabled,
    double? smoothedSpeedKmh,
    int? appliedBoostSteps,
    double? boostPercent,
    double? baseVolumePercent,
    String? activeSourceLabel,
  }) {
    return SpeedAutoVolumeLiveState(
      enabled: enabled ?? this.enabled,
      smoothedSpeedKmh: smoothedSpeedKmh ?? this.smoothedSpeedKmh,
      appliedBoostSteps: appliedBoostSteps ?? this.appliedBoostSteps,
      boostPercent: boostPercent ?? this.boostPercent,
      baseVolumePercent: baseVolumePercent ?? this.baseVolumePercent,
      activeSourceLabel: activeSourceLabel ?? this.activeSourceLabel,
    );
  }
}

/// Proveedor global GALA que opera en todas las pestañas cuando está habilitado.
class SpeedAutoVolumeNotifier extends Notifier<SpeedAutoVolumeLiveState> {
  static const MethodChannel _launcherChannel =
      MethodChannel('com.renaultsport.clio172/launcher');

  final SpeedAutoVolumeController _controller = SpeedAutoVolumeController();
  Timer? _evalTimer;
  bool _tickBusy = false;

  @override
  SpeedAutoVolumeLiveState build() {
    ref.listen<SpeedAutoVolumeSettings>(
      appSettingsProvider.select((s) => s.speedAutoVolume),
      (prev, next) {
        _syncTimerState(next.enabled);
        if (prev?.enabled == true && !next.enabled) {
          if (_controller.appliedBoostSteps <= 0) {
            _controller.reset();
            state = state.copyWith(
              enabled: false,
              appliedBoostSteps: 0,
              boostPercent: 0.0,
            );
          } else {
            unawaited(_evaluateTick());
          }
        } else {
          state = state.copyWith(enabled: next.enabled);
        }
      },
    );

    ref.onDispose(() {
      _evalTimer?.cancel();
      _evalTimer = null;
    });

    final initial = ref.read(appSettingsProvider).speedAutoVolume;
    _syncTimerState(initial.enabled);
    return SpeedAutoVolumeLiveState(
      enabled: initial.enabled,
      activeSourceLabel: AppL10n.pickSystem('SIN SEÑAL', 'NO SIGNAL'),
    );
  }

  void _syncTimerState(bool enabled) {
    final shouldRun = enabled || _controller.appliedBoostSteps > 0;
    if (shouldRun && (_evalTimer == null || !_evalTimer!.isActive)) {
      _evalTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(_evaluateTick()),
      );
    } else if (!shouldRun && _evalTimer != null) {
      _evalTimer?.cancel();
      _evalTimer = null;
    }
  }

  void notifyManualVolumeChange(int currentStep, int maxStep) {
    _controller.onManualUserVolume(
      currentStep: currentStep,
      maxStep: maxStep,
    );
    state = state.copyWith(
      baseVolumePercent: _controller.baseVolumePercent ??
          (maxStep > 0 ? (currentStep / maxStep).clamp(0.0, 1.0) : 0.0),
      appliedBoostSteps: _controller.appliedBoostSteps,
      boostPercent: maxStep > 0 ? (_controller.appliedBoostSteps / maxStep) : 0,
    );
  }

  Future<void> _evaluateTick() async {
    if (_tickBusy) return;
    _tickBusy = true;
    try {
      final settings = ref.read(appSettingsProvider).speedAutoVolume;
      if (!settings.enabled && _controller.appliedBoostSteps <= 0) {
        _controller.reset();
        _syncTimerState(false);
        return;
      }

      final resolvedSpeed = ref.read(resolvedVehicleSpeedProvider);
      final isUsb = ref.read(obdConnectionModeProvider).isUsbTransport;
      final sourceLabel = resolvedSpeed.localizedSourceLabel(
        AppL10n(Locale(AppL10n.systemIsSpanish ? 'es' : 'en')),
        isUsbTransport: isUsb,
      );

      final mediaState = ref.read(multimediaHubProvider);
      var currentStep = mediaState.currentStep;
      var maxStep = mediaState.maxStep;
      var isMuted = mediaState.isMuted;

      // Sincronización ligera del volumen físico actual (sin consultar carátulas)
      try {
        final volMap = await _launcherChannel
            .invokeMethod<Map<dynamic, dynamic>>('getVolumeState');
        if (volMap != null) {
          currentStep = (volMap['current'] as num?)?.toInt() ?? currentStep;
          maxStep = (volMap['max'] as num?)?.toInt() ?? maxStep;
          isMuted = (volMap['isMuted'] as bool?) ?? isMuted;
        }
      } catch (_) {}

      final decision = _controller.evaluate(
        speedKmh: resolvedSpeed.safeSpeedKmh,
        hasSpeedSignal: resolvedSpeed.hasSignal,
        settings: settings,
        currentSystemStep: currentStep,
        maxStep: maxStep,
        isMuted: isMuted,
        isAttenuated: mediaState.isAttenuated,
      );

      if (decision.stepDelta != 0) {
        await ref
            .read(multimediaHubProvider.notifier)
            .applyAutoVolumeDelta(decision.stepDelta);
      }

      if (!settings.enabled && decision.appliedBoostSteps <= 0) {
        _controller.reset();
        _syncTimerState(false);
      }

      state = SpeedAutoVolumeLiveState(
        enabled: settings.enabled,
        smoothedSpeedKmh: decision.smoothedSpeedKmh,
        appliedBoostSteps: decision.appliedBoostSteps,
        boostPercent:
            maxStep > 0 ? (decision.appliedBoostSteps / maxStep) : 0.0,
        baseVolumePercent: _controller.baseVolumePercent ??
            (maxStep > 0 ? (currentStep / maxStep).clamp(0.0, 1.0) : 0.0),
        activeSourceLabel: sourceLabel,
      );
    } finally {
      _tickBusy = false;
    }
  }
}

final speedAutoVolumeProvider =
    NotifierProvider<SpeedAutoVolumeNotifier, SpeedAutoVolumeLiveState>(
  SpeedAutoVolumeNotifier.new,
);
