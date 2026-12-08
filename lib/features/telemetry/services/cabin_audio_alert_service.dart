import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../vehicle_garage/models/vehicle_garage_models.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import '../models/obd_telemetry_frame.dart';

/// Configuración persistente de alertas audibles en cabina (Shift-Light + Voz TTS).
class CabinAudioAlertSettings {
  final bool enabled;
  final bool shiftBeepEnabled;
  final bool overheatVoiceEnabled;
  final double overheatThresholdC;
  final bool lowVoltageVoiceEnabled;
  final double lowVoltageThresholdV;
  final double beepVolume;

  const CabinAudioAlertSettings({
    this.enabled = true,
    this.shiftBeepEnabled = true,
    this.overheatVoiceEnabled = true,
    this.overheatThresholdC = 102.0,
    this.lowVoltageVoiceEnabled = true,
    this.lowVoltageThresholdV = 11.8,
    this.beepVolume = 0.75,
  });

  CabinAudioAlertSettings normalized() {
    return CabinAudioAlertSettings(
      enabled: enabled,
      shiftBeepEnabled: shiftBeepEnabled,
      overheatVoiceEnabled: overheatVoiceEnabled,
      overheatThresholdC: overheatThresholdC.clamp(95.0, 112.0),
      lowVoltageVoiceEnabled: lowVoltageVoiceEnabled,
      lowVoltageThresholdV: lowVoltageThresholdV.clamp(11.0, 12.6),
      beepVolume: beepVolume.clamp(0.2, 1.0),
    );
  }

  CabinAudioAlertSettings copyWith({
    bool? enabled,
    bool? shiftBeepEnabled,
    bool? overheatVoiceEnabled,
    double? overheatThresholdC,
    bool? lowVoltageVoiceEnabled,
    double? lowVoltageThresholdV,
    double? beepVolume,
  }) {
    return CabinAudioAlertSettings(
      enabled: enabled ?? this.enabled,
      shiftBeepEnabled: shiftBeepEnabled ?? this.shiftBeepEnabled,
      overheatVoiceEnabled: overheatVoiceEnabled ?? this.overheatVoiceEnabled,
      overheatThresholdC: overheatThresholdC ?? this.overheatThresholdC,
      lowVoltageVoiceEnabled:
          lowVoltageVoiceEnabled ?? this.lowVoltageVoiceEnabled,
      lowVoltageThresholdV: lowVoltageThresholdV ?? this.lowVoltageThresholdV,
      beepVolume: beepVolume ?? this.beepVolume,
    ).normalized();
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'shiftBeepEnabled': shiftBeepEnabled,
        'overheatVoiceEnabled': overheatVoiceEnabled,
        'overheatThresholdC': overheatThresholdC,
        'lowVoltageVoiceEnabled': lowVoltageVoiceEnabled,
        'lowVoltageThresholdV': lowVoltageThresholdV,
        'beepVolume': beepVolume,
      };

  factory CabinAudioAlertSettings.fromJson(Map<String, dynamic> json) {
    return CabinAudioAlertSettings(
      enabled: json['enabled'] as bool? ?? true,
      shiftBeepEnabled: json['shiftBeepEnabled'] as bool? ?? true,
      overheatVoiceEnabled: json['overheatVoiceEnabled'] as bool? ?? true,
      overheatThresholdC:
          (json['overheatThresholdC'] as num?)?.toDouble() ?? 102.0,
      lowVoltageVoiceEnabled: json['lowVoltageVoiceEnabled'] as bool? ?? true,
      lowVoltageThresholdV:
          (json['lowVoltageThresholdV'] as num?)?.toDouble() ?? 11.8,
      beepVolume: (json['beepVolume'] as num?)?.toDouble() ?? 0.75,
    ).normalized();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CabinAudioAlertSettings &&
        other.enabled == enabled &&
        other.shiftBeepEnabled == shiftBeepEnabled &&
        other.overheatVoiceEnabled == overheatVoiceEnabled &&
        other.overheatThresholdC == overheatThresholdC &&
        other.lowVoltageVoiceEnabled == lowVoltageVoiceEnabled &&
        other.lowVoltageThresholdV == lowVoltageThresholdV &&
        other.beepVolume == beepVolume;
  }

  @override
  int get hashCode => Object.hash(
        enabled,
        shiftBeepEnabled,
        overheatVoiceEnabled,
        overheatThresholdC,
        lowVoltageVoiceEnabled,
        lowVoltageThresholdV,
        beepVolume,
      );
}

typedef CabinToneSpec = ({
  int frequencyHz,
  int durationMs,
  double volume,
  int repeatCount,
  int gapMs,
});

typedef CabinVoiceSpec = ({
  String message,
  bool urgent,
});

/// Resultado determinista emitido por [CabinAudioAlertEvaluator].
class CabinAlertAction {
  final CabinToneSpec? tone;
  final CabinVoiceSpec? voice;

  const CabinAlertAction({
    this.tone,
    this.voice,
  });

  static const CabinAlertAction none = CabinAlertAction();

  bool get isEmpty => tone == null && voice == null;
}

/// Evaluador puro de alertas sonoras y de voz (sin canales nativos para pruebas deterministas).
class CabinAudioAlertEvaluator {
  DateTime? _lastShiftBeepAt;
  DateTime? _lastOverheatAt;
  DateTime? _lastLowVoltageAt;
  bool _overheatLatched = false;
  bool _lowVoltageLatched = false;
  ShiftLightStage _lastStage = ShiftLightStage.off;

  void resetSessionState() {
    _lastShiftBeepAt = null;
    _lastOverheatAt = null;
    _lastLowVoltageAt = null;
    _overheatLatched = false;
    _lowVoltageLatched = false;
    _lastStage = ShiftLightStage.off;
  }

  CabinAlertAction evaluate({
    required ObdTelemetryFrame frame,
    required VehicleEngineConfig engineConfig,
    required CabinAudioAlertSettings settings,
    DateTime? now,
    bool isSpanish = true,
  }) {
    final ts = now ?? frame.timestamp;
    if (!settings.enabled) {
      _lastStage = ShiftLightStage.off;
      return CabinAlertAction.none;
    }

    // 1. Prioridad máxima: Sobrecalentamiento del refrigerante
    if (settings.overheatVoiceEnabled) {
      if (frame.coolantTempC <= settings.overheatThresholdC - 4.0) {
        _overheatLatched = false;
      }
      if (frame.coolantTempC >= settings.overheatThresholdC &&
          frame.coolantTempC < 145.0) {
        final cooldownOk = _lastOverheatAt == null ||
            ts.difference(_lastOverheatAt!).inSeconds >= 45;
        if (!_overheatLatched || cooldownOk) {
          _overheatLatched = true;
          _lastOverheatAt = ts;
          return CabinAlertAction(
            tone: (
              frequencyHz: 1050,
              durationMs: 95,
              volume: settings.beepVolume,
              repeatCount: 2,
              gapMs: 70,
            ),
            voice: (
              message: isSpanish
                  ? 'Atención, temperatura de motor alta: ${frame.coolantTempC.round()} grados'
                  : 'Warning, high coolant temperature: ${frame.coolantTempC.round()} degrees',
              urgent: true,
            ),
          );
        }
      }
    }

    // 2. Voltaje de batería/alternador bajo (ignorando 0.0V de desconexión)
    if (settings.lowVoltageVoiceEnabled) {
      if (frame.batteryVolts >= settings.lowVoltageThresholdV + 0.3) {
        _lowVoltageLatched = false;
      }
      if (frame.batteryVolts > 6.0 &&
          frame.batteryVolts <= settings.lowVoltageThresholdV) {
        final cooldownOk = _lastLowVoltageAt == null ||
            ts.difference(_lastLowVoltageAt!).inSeconds >= 60;
        if (!_lowVoltageLatched || cooldownOk) {
          _lowVoltageLatched = true;
          _lastLowVoltageAt = ts;
          return CabinAlertAction(
            tone: (
              frequencyHz: 760,
              durationMs: 110,
              volume: settings.beepVolume,
              repeatCount: 2,
              gapMs: 80,
            ),
            voice: (
              message: isSpanish
                  ? 'Atención, voltaje de batería bajo: ${frame.batteryVolts.toStringAsFixed(1)} voltios'
                  : 'Warning, low battery voltage: ${frame.batteryVolts.toStringAsFixed(1)} volts',
              urgent: false,
            ),
          );
        }
      }
    }

    // 3. Shift-Light sonoro progresivo
    if (settings.shiftBeepEnabled) {
      final stage = frame.shiftLightStageFor(engineConfig);
      final stageEntered = stage != _lastStage;
      _lastStage = stage;

      switch (stage) {
        case ShiftLightStage.fuelCutLimiterFlash:
          final cooldownOk = _lastShiftBeepAt == null ||
              ts.difference(_lastShiftBeepAt!).inMilliseconds >= 350;
          if (stageEntered || cooldownOk) {
            _lastShiftBeepAt = ts;
            return CabinAlertAction(
              tone: (
                frequencyHz: 2150,
                durationMs: 55,
                volume: settings.beepVolume,
                repeatCount: 2,
                gapMs: 40,
              ),
            );
          }
        case ShiftLightStage.optimalGreenShift:
          final cooldownOk = _lastShiftBeepAt == null ||
              ts.difference(_lastShiftBeepAt!).inMilliseconds >= 650;
          if (stageEntered || cooldownOk) {
            _lastShiftBeepAt = ts;
            return CabinAlertAction(
              tone: (
                frequencyHz: 1480,
                durationMs: 85,
                volume: settings.beepVolume,
                repeatCount: 1,
                gapMs: 50,
              ),
            );
          }
        case ShiftLightStage.coldProtectionWarning:
          final cooldownOk = _lastShiftBeepAt == null ||
              ts.difference(_lastShiftBeepAt!).inMilliseconds >= 1800;
          if (stageEntered || cooldownOk) {
            _lastShiftBeepAt = ts;
            return CabinAlertAction(
              tone: (
                frequencyHz: 880,
                durationMs: 120,
                volume: settings.beepVolume,
                repeatCount: 1,
                gapMs: 50,
              ),
            );
          }
        case ShiftLightStage.off:
          break;
      }
    }

    return CabinAlertAction.none;
  }
}

/// Controlador Riverpod de alertas audibles en cabina (vía MethodChannel nativo).
class CabinAudioAlertNotifier extends Notifier<CabinAudioAlertSettings> {
  static const MethodChannel _launcherChannel =
      MethodChannel('com.renaultsport.clio172/launcher');
  static const String _prefKey = 'rs_cabin_audio_alerts_v1';

  final CabinAudioAlertEvaluator _evaluator = CabinAudioAlertEvaluator();

  @override
  CabinAudioAlertSettings build() {
    _loadSavedSettings();
    return const CabinAudioAlertSettings();
  }

  Future<void> _loadSavedSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          state = CabinAudioAlertSettings.fromJson(decoded);
        }
      }
    } catch (_) {}
  }

  Future<void> updateSettings(CabinAudioAlertSettings next) async {
    final normalized = next.normalized();
    state = normalized;
    if (!normalized.enabled) {
      _evaluator.resetSessionState();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, jsonEncode(normalized.toJson()));
    } catch (_) {}
  }

  Future<void> toggleMute() =>
      updateSettings(state.copyWith(enabled: !state.enabled));

  void evaluateTelemetryFrame(ObdTelemetryFrame frame) {
    final engineConfig = ref.read(vehicleGarageProvider).engineConfig;
    final action = _evaluator.evaluate(
      frame: frame,
      engineConfig: engineConfig,
      settings: state,
      isSpanish: AppL10n.systemIsSpanish,
    );
    if (action.isEmpty) return;

    if (action.tone != null) {
      _playTone(action.tone!);
    }
    if (action.voice != null) {
      _speak(action.voice!.message, urgent: action.voice!.urgent);
    }
  }

  Future<void> testShiftBeep() {
    return _playTone((
      frequencyHz: 1480,
      durationMs: 85,
      volume: state.beepVolume,
      repeatCount: 1,
      gapMs: 50,
    ));
  }

  Future<void> testVoiceAlert() async {
    await _playTone((
      frequencyHz: 1050,
      durationMs: 85,
      volume: state.beepVolume,
      repeatCount: 2,
      gapMs: 65,
    ));
    await _speak(
      AppL10n.pickSystem(
        'Prueba de alertas audibles de RS Digital Cockpit activa',
        'RS Digital Cockpit cabin voice alerts test active',
      ),
      urgent: true,
    );
  }

  Future<void> _playTone(CabinToneSpec tone) async {
    try {
      await _launcherChannel.invokeMethod<bool>(
        'playCabinTone',
        <String, dynamic>{
          'frequencyHz': tone.frequencyHz,
          'durationMs': tone.durationMs,
          'volume': tone.volume,
          'repeatCount': tone.repeatCount,
          'gapMs': tone.gapMs,
        },
      );
    } catch (_) {}
  }

  Future<void> _speak(String message, {bool urgent = false}) async {
    try {
      await _launcherChannel.invokeMethod<bool>(
        'speakCabinAlert',
        <String, dynamic>{
          'message': message,
          'urgent': urgent,
          'lang': AppL10n.systemIsSpanish ? 'es' : 'en',
        },
      );
    } catch (_) {}
  }
}

final cabinAudioAlertProvider =
    NotifierProvider<CabinAudioAlertNotifier, CabinAudioAlertSettings>(
  CabinAudioAlertNotifier.new,
);
