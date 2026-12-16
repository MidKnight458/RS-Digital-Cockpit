import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../cloud_sync_fcm/blackbox_realtime_service.dart';
import '../../cloud_sync_fcm/fcm_notification_service.dart';
import '../models/obd_telemetry_frame.dart';
import '../services/cabin_audio_alert_service.dart';
import '../services/elm327_service.dart';

enum ZeroToHundredPhase {
  waitingForStop,
  armedReady,
  running,
  completed,
}

class ZeroToHundredSprintState {
  final ZeroToHundredPhase phase;
  final double liveSpeedKmh;
  final double elapsedSec;
  final double? zeroToThirtySec;
  final double? zeroToSixtySec;
  final double? lastCompletedSec;
  final double? bestZeroToHundredSec;
  final double? eighthMileSec;
  final double? quarterMileSec;
  final double runDistanceMeters;
  final double targetDistanceMeters;
  final bool usingObdSpeed;

  const ZeroToHundredSprintState({
    this.phase = ZeroToHundredPhase.waitingForStop,
    this.liveSpeedKmh = 0.0,
    this.elapsedSec = 0.0,
    this.zeroToThirtySec,
    this.zeroToSixtySec,
    this.lastCompletedSec,
    this.bestZeroToHundredSec,
    this.eighthMileSec,
    this.quarterMileSec,
    this.runDistanceMeters = 0.0,
    this.targetDistanceMeters = 402.336,
    this.usingObdSpeed = false,
  });

  ZeroToHundredSprintState copyWith({
    ZeroToHundredPhase? phase,
    double? liveSpeedKmh,
    double? elapsedSec,
    double? zeroToThirtySec,
    bool clearZeroToThirty = false,
    double? zeroToSixtySec,
    bool clearZeroToSixty = false,
    double? lastCompletedSec,
    bool clearLastCompleted = false,
    double? bestZeroToHundredSec,
    bool clearBest = false,
    double? eighthMileSec,
    bool clearEighthMile = false,
    double? quarterMileSec,
    bool clearQuarterMile = false,
    double? runDistanceMeters,
    double? targetDistanceMeters,
    bool? usingObdSpeed,
  }) {
    return ZeroToHundredSprintState(
      phase: phase ?? this.phase,
      liveSpeedKmh: liveSpeedKmh ?? this.liveSpeedKmh,
      elapsedSec: elapsedSec ?? this.elapsedSec,
      zeroToThirtySec:
          clearZeroToThirty ? null : (zeroToThirtySec ?? this.zeroToThirtySec),
      zeroToSixtySec:
          clearZeroToSixty ? null : (zeroToSixtySec ?? this.zeroToSixtySec),
      lastCompletedSec: clearLastCompleted
          ? null
          : (lastCompletedSec ?? this.lastCompletedSec),
      bestZeroToHundredSec: clearBest
          ? null
          : (bestZeroToHundredSec ?? this.bestZeroToHundredSec),
      eighthMileSec:
          clearEighthMile ? null : (eighthMileSec ?? this.eighthMileSec),
      quarterMileSec:
          clearQuarterMile ? null : (quarterMileSec ?? this.quarterMileSec),
      runDistanceMeters: runDistanceMeters ?? this.runDistanceMeters,
      targetDistanceMeters: targetDistanceMeters ?? this.targetDistanceMeters,
      usingObdSpeed: usingObdSpeed ?? this.usingObdSpeed,
    );
  }
}

enum ObdConnectionMode {
  realElm327Bluetooth,
  trackSimulator,
}

/// Dispositivo Bluetooth emparejado en Android (Adaptador OBD2 ELM327)
class PairedBluetoothObdDevice {
  final String name;
  final String macAddress;

  const PairedBluetoothObdDevice({
    required this.name,
    required this.macAddress,
  });

  bool get looksLikeObdAdapter {
    final upper = name.toUpperCase();
    return upper.contains('OBD') ||
        upper.contains('ELM') ||
        upper.contains('VLINK') ||
        upper.contains('KONNWEI') ||
        upper.contains('VEEPEAK');
  }
}

class ObdAdapterState {
  final bool ecuEnabled; // Switch ON/OFF maestro de ECU Bluetooth
  final ObdConnectionMode mode;
  final ObdLinkStatus linkStatus;
  final ObdPollingProfile activePollingProfile;
  final List<PairedBluetoothObdDevice> pairedDevices;
  final String? selectedMacAddress;
  final String? selectedDeviceName;
  final bool isConnecting;
  final bool isConnected;
  final int reconnectAttempt;
  final String statusText;
  final bool autoConnectEnabled;
  final bool autoSaveOnEngineOff;
  final String? lastAutoSaveSummary;

  const ObdAdapterState({
    this.ecuEnabled = true,
    this.mode = ObdConnectionMode.realElm327Bluetooth,
    this.linkStatus = ObdLinkStatus.disconnected,
    this.activePollingProfile = ObdPollingProfile.rpmOnly,
    this.pairedDevices = const <PairedBluetoothObdDevice>[],
    this.selectedMacAddress,
    this.selectedDeviceName,
    this.isConnecting = false,
    this.isConnected = false,
    this.reconnectAttempt = 0,
    this.statusText = 'Selecciona tu adaptador OBD2 en ECU',
    this.autoConnectEnabled = true,
    this.autoSaveOnEngineOff = true,
    this.lastAutoSaveSummary,
  });

  ObdAdapterState copyWith({
    bool? ecuEnabled,
    ObdConnectionMode? mode,
    ObdLinkStatus? linkStatus,
    ObdPollingProfile? activePollingProfile,
    List<PairedBluetoothObdDevice>? pairedDevices,
    String? selectedMacAddress,
    String? selectedDeviceName,
    bool? isConnecting,
    bool? isConnected,
    int? reconnectAttempt,
    String? statusText,
    bool? autoConnectEnabled,
    bool? autoSaveOnEngineOff,
    String? lastAutoSaveSummary,
  }) {
    return ObdAdapterState(
      ecuEnabled: ecuEnabled ?? this.ecuEnabled,
      mode: mode ?? this.mode,
      linkStatus: linkStatus ?? this.linkStatus,
      activePollingProfile: activePollingProfile ?? this.activePollingProfile,
      pairedDevices: pairedDevices ?? this.pairedDevices,
      selectedMacAddress: selectedMacAddress ?? this.selectedMacAddress,
      selectedDeviceName: selectedDeviceName ?? this.selectedDeviceName,
      isConnecting: isConnecting ?? this.isConnecting,
      isConnected: isConnected ?? this.isConnected,
      reconnectAttempt: reconnectAttempt ?? this.reconnectAttempt,
      statusText: statusText ?? this.statusText,
      autoConnectEnabled: autoConnectEnabled ?? this.autoConnectEnabled,
      autoSaveOnEngineOff: autoSaveOnEngineOff ?? this.autoSaveOnEngineOff,
      lastAutoSaveSummary: lastAutoSaveSummary ?? this.lastAutoSaveSummary,
    );
  }
}

class TelemetrySessionStats {
  final double peakRpm;
  final int maxSpeedKmh;
  final double maxCoolantTempC;
  final double? bestZeroToHundredSec;
  final int totalSamples;

  const TelemetrySessionStats({
    this.peakRpm = 0.0,
    this.maxSpeedKmh = 0,
    this.maxCoolantTempC = 0.0,
    this.bestZeroToHundredSec,
    this.totalSamples = 0,
  });

  TelemetrySessionStats copyWith({
    double? peakRpm,
    int? maxSpeedKmh,
    double? maxCoolantTempC,
    double? bestZeroToHundredSec,
    int? totalSamples,
  }) {
    return TelemetrySessionStats(
      peakRpm: peakRpm ?? this.peakRpm,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      maxCoolantTempC: maxCoolantTempC ?? this.maxCoolantTempC,
      bestZeroToHundredSec: bestZeroToHundredSec ?? this.bestZeroToHundredSec,
      totalSamples: totalSamples ?? this.totalSamples,
    );
  }
}

/// Gestión reactiva del Adaptador OBD-II Bluetooth (ELM327) con Switch Maestro ON/OFF,
/// detección real de desconexión, reconexión automática ante caídas/timeouts y perfil K-Line dinámico.
class ObdConnectionModeNotifier extends Notifier<ObdAdapterState> {
  static const MethodChannel _rfcommChannel =
      MethodChannel('com.renaultsport.clio172/rfcomm');
  static const MethodChannel _launcherChannel =
      MethodChannel('com.renaultsport.clio172/launcher');
  static const String _savedMacKey = 'rs_obd_saved_mac';
  static const String _savedNameKey = 'rs_obd_saved_name';
  static const String _savedEcuEnabledKey = 'rs_ecu_bt_enabled';
  static const String _savedAutoConnectKey = 'rs_obd_auto_connect';
  static const String _savedAutoSaveKey = 'rs_blackbox_auto_save';

  late final RealElm327BluetoothDataSource _realDataSource;
  late final Clio172TrackSimulatorDataSource _simulatorDataSource;
  StreamSubscription<ObdLinkStatus>? _realLinkSub;
  Timer? _autoReconnectTimer;
  int _connectAttemptId = 0;
  ObdLinkStatus _previousRealLinkStatus = ObdLinkStatus.disconnected;
  bool _sessionAutoSavedForCurrentRun = false;

  @override
  ObdAdapterState build() {
    _realDataSource = RealElm327BluetoothDataSource();
    _simulatorDataSource = Clio172TrackSimulatorDataSource();

    _realLinkSub = _realDataSource.linkStatusStream.listen(_onRealLinkStatus);

    ref.onDispose(() {
      _connectAttemptId++;
      _cancelAutoReconnect();
      _realLinkSub?.cancel();
      _realDataSource.disconnect();
      _simulatorDataSource.disconnect();
    });

    _loadSavedAdapterAndScan();
    return ObdAdapterState(
      statusText: AppL10n.pickSystem(
        'Selecciona tu adaptador OBD2 en ECU',
        'Select your OBD2 adapter in ECU',
      ),
    );
  }

  ObdDataSource get activeDataSource =>
      state.mode == ObdConnectionMode.trackSimulator
          ? _simulatorDataSource
          : _realDataSource;

  void updatePollingProfile(
    ObdPollingProfile profile, {
    required bool includeExtendedPids,
  }) {
    _realDataSource.setPollingProfile(
      profile,
      includeExtendedPids: includeExtendedPids,
    );
    _simulatorDataSource.setPollingProfile(
      profile,
      includeExtendedPids: includeExtendedPids,
    );
    if (state.activePollingProfile != profile) {
      state = state.copyWith(activePollingProfile: profile);
    }
  }

  void _onRealLinkStatus(ObdLinkStatus linkStatus) {
    final previousStatus = _previousRealLinkStatus;
    _previousRealLinkStatus = linkStatus;

    if (!state.ecuEnabled ||
        state.mode != ObdConnectionMode.realElm327Bluetooth) {
      return;
    }

    final devName = state.selectedDeviceName ?? 'ELM327';
    switch (linkStatus) {
      case ObdLinkStatus.connectedEcuReady:
        _cancelAutoReconnect();
        _sessionAutoSavedForCurrentRun = false;
        state = state.copyWith(
          linkStatus: linkStatus,
          isConnecting: false,
          isConnected: true,
          reconnectAttempt: 0,
          statusText: AppL10n.pickSystem(
            'Conectado a $devName (KWP2000 10.4 kbps)',
            'Connected to $devName (KWP2000 10.4 kbps)',
          ),
        );
      case ObdLinkStatus.adapterConnectedEcuWaiting:
        _cancelAutoReconnect();
        state = state.copyWith(
          linkStatus: linkStatus,
          isConnecting: false,
          isConnected: false,
          reconnectAttempt: 0,
          statusText: AppL10n.pickSystem(
            '$devName enlazado • Esperando contacto del vehículo (ECU)...',
            '$devName paired • Waiting for vehicle ignition (ECU)...',
          ),
        );
        if (previousStatus == ObdLinkStatus.connectedEcuReady &&
            state.autoSaveOnEngineOff &&
            !_sessionAutoSavedForCurrentRun) {
          unawaited(_tryAutoSaveSessionToBlackbox());
        }
      case ObdLinkStatus.reconnecting:
        state = state.copyWith(
          linkStatus: ObdLinkStatus.reconnecting,
          isConnecting: false,
          isConnected: false,
          statusText: AppL10n.pickSystem(
            'OBD2 desconectado o sin respuesta. Reintentando conexión automática...',
            'OBD2 disconnected or unresponsive. Retrying connection automatically...',
          ),
        );
        if (previousStatus == ObdLinkStatus.connectedEcuReady &&
            state.autoSaveOnEngineOff &&
            !_sessionAutoSavedForCurrentRun) {
          unawaited(_tryAutoSaveSessionToBlackbox());
        }
        _scheduleAutoReconnect();
      case ObdLinkStatus.connecting:
      case ObdLinkStatus.disconnected:
        break;
    }
  }

  Future<void> _tryAutoSaveSessionToBlackbox() async {
    final stats = ref.read(telemetrySessionStatsProvider);
    if (stats.totalSamples < 15 || stats.peakRpm < 500) return;
    _sessionAutoSavedForCurrentRun = true;
    try {
      await ref
          .read(blackboxRealtimeProvider.notifier)
          .syncCurrentSessionToCloud();
      final summary = AppL10n.pickSystem(
        'Sesión guardada automáticamente (${stats.peakRpm.round()} RPM máx, ${stats.maxSpeedKmh} km/h)',
        'Session auto-saved (${stats.peakRpm.round()} peak RPM, ${stats.maxSpeedKmh} km/h)',
      );
      state = state.copyWith(lastAutoSaveSummary: summary);
      await ref.read(fcmTopicsProvider.notifier).triggerSystemNotification(
            title: AppL10n.pickSystem('BLACKBOX GUARDADO', 'BLACKBOX SAVED'),
            body: summary,
            topic: 'clio_rs_maintenance',
          );
    } catch (_) {}
  }

  void _cancelAutoReconnect() {
    _autoReconnectTimer?.cancel();
    _autoReconnectTimer = null;
  }

  void _scheduleAutoReconnect() {
    if (!state.ecuEnabled ||
        state.mode != ObdConnectionMode.realElm327Bluetooth ||
        state.selectedMacAddress == null) {
      return;
    }
    if (_autoReconnectTimer != null && _autoReconnectTimer!.isActive) return;

    final nextAttempt = state.reconnectAttempt + 1;
    final delaySec = switch (nextAttempt) {
      1 => 4,
      2 => 6,
      3 => 8,
      _ => 10,
    };

    final devName = state.selectedDeviceName ?? 'ELM327';
    state = state.copyWith(
      linkStatus: ObdLinkStatus.reconnecting,
      isConnecting: false,
      isConnected: false,
      reconnectAttempt: nextAttempt,
      statusText: AppL10n.pickSystem(
        '$devName desconectado • Reintentando en ${delaySec}s (intento #$nextAttempt)...',
        '$devName disconnected • Retrying in ${delaySec}s (attempt #$nextAttempt)...',
      ),
    );

    _autoReconnectTimer = Timer(Duration(seconds: delaySec), () {
      _autoReconnectTimer = null;
      if (!state.ecuEnabled ||
          state.mode != ObdConnectionMode.realElm327Bluetooth ||
          state.selectedMacAddress == null ||
          state.isConnected) {
        return;
      }
      connectToBluetoothAdapter(
        macAddress: state.selectedMacAddress!,
        deviceName: state.selectedDeviceName ?? 'ELM327 OBD-II',
        isAutoRetry: true,
      );
    });
  }

  Future<void> _loadSavedAdapterAndScan() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ecuEnabled = prefs.getBool(_savedEcuEnabledKey) ?? true;
      final autoConnect = prefs.getBool(_savedAutoConnectKey) ?? true;
      final autoSave = prefs.getBool(_savedAutoSaveKey) ?? true;
      final savedMac = prefs.getString(_savedMacKey);
      final savedName = prefs.getString(_savedNameKey);

      state = state.copyWith(
        ecuEnabled: ecuEnabled,
        autoConnectEnabled: autoConnect,
        autoSaveOnEngineOff: autoSave,
        selectedMacAddress: savedMac,
        selectedDeviceName:
            savedName ?? (savedMac != null ? 'ELM327 OBD-II' : null),
        statusText: ecuEnabled
            ? state.statusText
            : AppL10n.pickSystem(
                'ECU Bluetooth apagado (sin interferencia con audio)',
                'Bluetooth ECU off (no audio interference)',
              ),
      );

      if (!ecuEnabled) return;

      await scanPairedBluetoothDevices();
      if (!state.ecuEnabled || !autoConnect || _connectAttemptId != 0) return;

      if (savedMac != null) {
        await connectToBluetoothAdapter(
          macAddress: savedMac,
          deviceName: savedName ?? 'ELM327 OBD-II',
        );
      } else {
        final firstObd =
            state.pairedDevices.where((d) => d.looksLikeObdAdapter).firstOrNull;
        if (firstObd != null) {
          await connectToBluetoothAdapter(
            macAddress: firstObd.macAddress,
            deviceName: firstObd.name,
          );
        }
      }
    } catch (_) {}
  }

  Future<void> setAutoConnectEnabled(bool enabled) async {
    state = state.copyWith(autoConnectEnabled: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedAutoConnectKey, enabled);
    } catch (_) {}
  }

  Future<void> setAutoSaveOnEngineOff(bool enabled) async {
    state = state.copyWith(autoSaveOnEngineOff: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedAutoSaveKey, enabled);
    } catch (_) {}
  }

  Future<void> onAppResumed() async {
    if (!state.ecuEnabled ||
        !state.autoConnectEnabled ||
        state.mode != ObdConnectionMode.realElm327Bluetooth ||
        state.isConnecting ||
        state.isConnected) {
      return;
    }
    if (state.linkStatus == ObdLinkStatus.disconnected &&
        state.selectedMacAddress != null) {
      await reconnectNow();
    }
  }

  /// Switch Maestro ON / OFF de la ECU Bluetooth (para usar solo multimedia sin interferencias)
  Future<void> setEcuEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedEcuEnabledKey, enabled);
    } catch (_) {}

    if (!enabled) {
      _connectAttemptId++;
      _cancelAutoReconnect();
      state = state.copyWith(
        ecuEnabled: false,
        mode: ObdConnectionMode.realElm327Bluetooth,
        linkStatus: ObdLinkStatus.disconnected,
        isConnecting: false,
        isConnected: false,
        reconnectAttempt: 0,
        statusText: AppL10n.pickSystem(
          'ECU Bluetooth apagado (sin interferencia con audio)',
          'Bluetooth ECU off (no audio interference)',
        ),
      );
      await _realDataSource.disconnect();
      await _simulatorDataSource.disconnect();
      return;
    }

    state = state.copyWith(
      ecuEnabled: true,
      linkStatus: ObdLinkStatus.disconnected,
      isConnecting: false,
      reconnectAttempt: 0,
      statusText: AppL10n.pickSystem(
        'ECU activada. Buscando adaptador OBD2...',
        'ECU enabled. Scanning for OBD2 adapter...',
      ),
    );
    await scanPairedBluetoothDevices();
    if (state.ecuEnabled && state.selectedMacAddress != null) {
      await connectToBluetoothAdapter(
        macAddress: state.selectedMacAddress!,
        deviceName: state.selectedDeviceName ?? 'ELM327 OBD-II',
      );
    }
  }

  Future<void> scanPairedBluetoothDevices() async {
    if (!state.ecuEnabled) return;
    try {
      final rawList =
          await _rfcommChannel.invokeMethod<List<dynamic>>('getPairedDevices');
      if (rawList == null) return;

      final devices = rawList
          .map((item) {
            final map =
                Map<String, dynamic>.from(item as Map<dynamic, dynamic>);
            return PairedBluetoothObdDevice(
              name: (map['name'] as String?) ??
                  AppL10n.pickSystem(
                    'Dispositivo Bluetooth',
                    'Bluetooth Device',
                  ),
              macAddress: (map['address'] as String?) ?? '',
            );
          })
          .where((d) => d.macAddress.isNotEmpty)
          .toList();

      devices.sort((a, b) {
        if (a.looksLikeObdAdapter && !b.looksLikeObdAdapter) return -1;
        if (!a.looksLikeObdAdapter && b.looksLikeObdAdapter) return 1;
        return a.name.compareTo(b.name);
      });

      state = state.copyWith(
        pairedDevices: devices,
        statusText: state.isConnected || state.isConnecting
            ? state.statusText
            : (devices.isEmpty
                ? AppL10n.pickSystem(
                    'Vincula tu ELM327 en Ajustes Bluetooth',
                    'Pair your ELM327 in Bluetooth Settings',
                  )
                : AppL10n.pickSystem(
                    '${devices.length} dispositivos Bluetooth detectados',
                    '${devices.length} Bluetooth devices detected',
                  )),
      );
    } catch (_) {
      state = state.copyWith(
        statusText: AppL10n.pickSystem(
          'Activa el permiso de Bluetooth para buscar adaptadores',
          'Enable Bluetooth permission to scan for adapters',
        ),
      );
    }
  }

  Future<void> openSystemBluetoothSettings() async {
    try {
      await _launcherChannel.invokeMethod<bool>('openBluetoothSettings');
    } catch (_) {}
  }

  Future<void> cancelConnecting() async {
    _connectAttemptId++;
    _cancelAutoReconnect();
    state = state.copyWith(
      linkStatus: ObdLinkStatus.disconnected,
      isConnecting: false,
      isConnected: false,
      reconnectAttempt: 0,
      statusText: AppL10n.pickSystem(
        'Conexión cancelada. Elige un adaptador o toca Reconectar.',
        'Connection canceled. Select an adapter or tap Reconnect.',
      ),
    );
    await _realDataSource.disconnect();
  }

  Future<void> reconnectNow() async {
    if (!state.ecuEnabled ||
        state.mode != ObdConnectionMode.realElm327Bluetooth ||
        state.selectedMacAddress == null) {
      return;
    }
    state = state.copyWith(reconnectAttempt: 0);
    await connectToBluetoothAdapter(
      macAddress: state.selectedMacAddress!,
      deviceName: state.selectedDeviceName ?? 'ELM327 OBD-II',
    );
  }

  Future<void> connectToBluetoothAdapter({
    required String macAddress,
    required String deviceName,
    bool isAutoRetry = false,
  }) async {
    final attemptId = ++_connectAttemptId;
    _cancelAutoReconnect();

    state = state.copyWith(
      ecuEnabled: true,
      mode: ObdConnectionMode.realElm327Bluetooth,
      linkStatus: ObdLinkStatus.connecting,
      selectedMacAddress: macAddress,
      selectedDeviceName: deviceName,
      isConnecting: true,
      isConnected: false,
      reconnectAttempt: isAutoRetry ? state.reconnectAttempt : 0,
      statusText: isAutoRetry
          ? AppL10n.pickSystem(
              'Reconectando a $deviceName...',
              'Reconnecting to $deviceName...',
            )
          : AppL10n.pickSystem(
              'Conectando a $deviceName ($macAddress)...',
              'Connecting to $deviceName ($macAddress)...',
            ),
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedEcuEnabledKey, true);
      await prefs.setString(_savedMacKey, macAddress);
      await prefs.setString(_savedNameKey, deviceName);
    } catch (_) {}

    await _simulatorDataSource.disconnect();
    if (_realDataSource.currentLinkStatus != ObdLinkStatus.disconnected) {
      await _realDataSource.disconnect();
    }

    if (attemptId != _connectAttemptId) return;

    try {
      await _realDataSource.connect(macAddress: macAddress);

      if (attemptId != _connectAttemptId) return;

      if (!state.ecuEnabled ||
          state.mode != ObdConnectionMode.realElm327Bluetooth) {
        await _realDataSource.disconnect();
        return;
      }

      final liveStatus = _realDataSource.currentLinkStatus;
      if (liveStatus == ObdLinkStatus.connectedEcuReady) {
        state = state.copyWith(
          linkStatus: liveStatus,
          isConnecting: false,
          isConnected: true,
          reconnectAttempt: 0,
          statusText: AppL10n.pickSystem(
            'Conectado a $deviceName (KWP2000 10.4 kbps)',
            'Connected to $deviceName (KWP2000 10.4 kbps)',
          ),
        );
      } else if (liveStatus == ObdLinkStatus.adapterConnectedEcuWaiting) {
        state = state.copyWith(
          linkStatus: liveStatus,
          isConnecting: false,
          isConnected: false,
          reconnectAttempt: 0,
          statusText: AppL10n.pickSystem(
            '$deviceName enlazado • Esperando contacto del vehículo (ECU)...',
            '$deviceName paired • Waiting for vehicle ignition (ECU)...',
          ),
        );
      }
    } catch (_) {
      if (attemptId != _connectAttemptId) return;
      state = state.copyWith(
        linkStatus: ObdLinkStatus.reconnecting,
        isConnecting: false,
        isConnected: false,
      );
      _scheduleAutoReconnect();
    }
  }

  Future<void> setConnectionMode(ObdConnectionMode nextMode) async {
    _connectAttemptId++;
    _cancelAutoReconnect();
    if (nextMode == ObdConnectionMode.trackSimulator) {
      await _realDataSource.disconnect();
      await _simulatorDataSource.connect();
      state = state.copyWith(
        ecuEnabled: true,
        mode: ObdConnectionMode.trackSimulator,
        linkStatus: ObdLinkStatus.connectedEcuReady,
        isConnecting: false,
        isConnected: true,
        reconnectAttempt: 0,
        statusText: AppL10n.pickSystem(
          'Simulador F4R Activo',
          'F4R Simulator Active',
        ),
      );
    } else {
      await _simulatorDataSource.disconnect();
      state = state.copyWith(
        mode: ObdConnectionMode.realElm327Bluetooth,
        linkStatus: _realDataSource.currentLinkStatus,
        isConnecting: false,
        isConnected: _realDataSource.isConnected,
        reconnectAttempt: 0,
        statusText: state.selectedDeviceName != null
            ? AppL10n.pickSystem(
                'Listo para conectar a ${state.selectedDeviceName}',
                'Ready to connect to ${state.selectedDeviceName}',
              )
            : AppL10n.pickSystem(
                'Selecciona tu adaptador OBD2 en la pestaña ECU',
                'Select your OBD2 adapter in the ECU tab',
              ),
      );
      if (state.ecuEnabled && state.selectedMacAddress != null) {
        await connectToBluetoothAdapter(
          macAddress: state.selectedMacAddress!,
          deviceName: state.selectedDeviceName ?? 'ELM327',
        );
      }
    }
  }

  void toggleSimulatorEngineWarmth() {
    _simulatorDataSource.toggleColdWarmEngineDemo();
  }
}

final obdConnectionModeProvider =
    NotifierProvider<ObdConnectionModeNotifier, ObdAdapterState>(
  ObdConnectionModeNotifier.new,
);

final obdTelemetryStreamProvider =
    StreamProvider<ObdTelemetryFrame>((ref) async* {
  final ecuEnabled =
      ref.watch(obdConnectionModeProvider.select((s) => s.ecuEnabled));
  final mode = ref.watch(obdConnectionModeProvider.select((s) => s.mode));
  final linkStatus =
      ref.watch(obdConnectionModeProvider.select((s) => s.linkStatus));
  final notifier = ref.read(obdConnectionModeProvider.notifier);
  final dataSource = notifier.activeDataSource;

  if (!ecuEnabled) {
    yield ObdTelemetryFrame.initial(isSimulator: false);
    return;
  }

  if (mode == ObdConnectionMode.trackSimulator && !dataSource.isConnected) {
    await dataSource.connect();
  }

  if (mode == ObdConnectionMode.realElm327Bluetooth &&
      (linkStatus == ObdLinkStatus.disconnected ||
          linkStatus == ObdLinkStatus.reconnecting)) {
    yield ObdTelemetryFrame.initial(isSimulator: false);
    return;
  }

  yield dataSource.currentFrame.copyWith(
    isSimulator: mode == ObdConnectionMode.trackSimulator,
  );

  await for (final frame in dataSource.telemetryStream) {
    final enrichedFrame = frame.copyWith(
      isSimulator: mode == ObdConnectionMode.trackSimulator,
    );
    ref.read(telemetrySessionStatsProvider.notifier).recordFrame(enrichedFrame);
    ref.read(cabinAudioAlertProvider.notifier).evaluateTelemetryFrame(
          enrichedFrame,
        );
    yield enrichedFrame;
  }
});

final obdTerminalLogsProvider = StreamProvider<List<String>>((ref) async* {
  ref.watch(obdConnectionModeProvider.select((s) => s.mode));
  ref.watch(obdConnectionModeProvider.select((s) => s.ecuEnabled));
  final dataSource =
      ref.read(obdConnectionModeProvider.notifier).activeDataSource;
  yield dataSource.currentLogs;
  yield* dataSource.rawTerminalLogStream;
});

class ZeroToHundredSprintNotifier extends Notifier<ZeroToHundredSprintState> {
  static const String _prefBestSprintKey = 'rs_best_zero_to_hundred_sec';
  static const double armStopThresholdKmh = 2.5;
  static const double launchStartThresholdKmh = 4.0;
  static const double minValidSprintSec = 2.5;
  static const double maxValidSprintSec = 35.0;

  static const double eighthMileMeters = 201.168;
  static const double quarterMileMeters = 402.336;

  DateTime? _sprintStartedAt;
  DateTime? _lastObdSampleAt;
  DateTime? _prevSampleAt;
  double _prevSpeedKmh = 0.0;
  Timer? _tickTimer;

  @override
  ZeroToHundredSprintState build() {
    _loadPersistedBest();
    ref.onDispose(() {
      _tickTimer?.cancel();
      _tickTimer = null;
    });
    return const ZeroToHundredSprintState();
  }

  Future<void> _loadPersistedBest() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_prefBestSprintKey);
      if (saved != null && saved >= minValidSprintSec) {
        state = state.copyWith(bestZeroToHundredSec: saved);
      }
    } catch (_) {}
  }

  void _startUiTickTimer() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final started = _sprintStartedAt;
      if (state.phase != ZeroToHundredPhase.running || started == null) {
        _tickTimer?.cancel();
        _tickTimer = null;
        return;
      }
      final elapsed =
          DateTime.now().difference(started).inMilliseconds / 1000.0;
      if (elapsed > maxValidSprintSec) {
        _tickTimer?.cancel();
        _tickTimer = null;
        _sprintStartedAt = null;
        state = state.copyWith(
          phase: ZeroToHundredPhase.waitingForStop,
          elapsedSec: 0.0,
        );
        return;
      }
      state = state.copyWith(elapsedSec: elapsed);
    });
  }

  void _stopUiTickTimer() {
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  Future<void> _persistBest(double val) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefBestSprintKey, val);
    } catch (_) {}
  }

  /// Procesa muestras de velocidad (OBD2 prioritario o GPS) para medir 0-100 km/h automáticamente.
  void ingestSpeedSample(
    double speedKmh, {
    DateTime? now,
    bool isObd = false,
    bool isSimulator = false,
  }) {
    final ts = now ?? DateTime.now();
    if (isObd) {
      _lastObdSampleAt = ts;
    } else if (_lastObdSampleAt != null &&
        ts.difference(_lastObdSampleAt!).inSeconds < 2) {
      return;
    }

    final safeSpeed = speedKmh.isFinite ? speedKmh.clamp(0.0, 320.0) : 0.0;
    var nextPhase = state.phase;
    var nextElapsed = state.elapsedSec;
    var nextZeroThirty = state.zeroToThirtySec;
    var nextZeroSixty = state.zeroToSixtySec;
    var nextEighth = state.eighthMileSec;
    var nextQuarter = state.quarterMileSec;
    var nextDistance = state.runDistanceMeters;
    var nextLast = state.lastCompletedSec;
    var nextBest = state.bestZeroToHundredSec;

    double accumulateDistance(
      double currentDistance,
      DateTime started,
      double? prevThirty,
    ) {
      if (_prevSampleAt == null) return currentDistance;
      final dtSec = ts.difference(_prevSampleAt!).inMilliseconds / 1000.0;
      if (dtSec <= 0 || dtSec > 4.0) return currentDistance;
      final stepMeters = ((_prevSpeedKmh + safeSpeed) * 0.5 / 3.6) * dtSec;
      final updated = currentDistance + stepMeters;
      final prevElapsed =
          _prevSampleAt!.difference(started).inMilliseconds / 1000.0;
      final currElapsed = ts.difference(started).inMilliseconds / 1000.0;

      if (nextEighth == null && updated >= eighthMileMeters && stepMeters > 0) {
        final frac =
            ((eighthMileMeters - currentDistance) / stepMeters).clamp(0.0, 1.0);
        final crossing = prevElapsed + ((currElapsed - prevElapsed) * frac);
        if (crossing >= 1.5 && crossing <= maxValidSprintSec) {
          nextEighth = double.parse(crossing.toStringAsFixed(2));
        }
      }
      if (nextQuarter == null &&
          updated >= quarterMileMeters &&
          stepMeters > 0) {
        final frac = ((quarterMileMeters - currentDistance) / stepMeters)
            .clamp(0.0, 1.0);
        final crossing = prevElapsed + ((currElapsed - prevElapsed) * frac);
        if (crossing >= 3.0 && crossing <= maxValidSprintSec) {
          nextQuarter = double.parse(crossing.toStringAsFixed(2));
        }
      }
      return updated;
    }

    switch (state.phase) {
      case ZeroToHundredPhase.waitingForStop:
        if (safeSpeed <= armStopThresholdKmh) {
          nextPhase = ZeroToHundredPhase.armedReady;
          nextElapsed = 0.0;
          nextZeroThirty = null;
          nextZeroSixty = null;
          nextEighth = null;
          nextQuarter = null;
          nextDistance = 0.0;
          _sprintStartedAt = null;
          _stopUiTickTimer();
        }
      case ZeroToHundredPhase.completed:
        if (safeSpeed <= armStopThresholdKmh) {
          nextPhase = ZeroToHundredPhase.armedReady;
          nextElapsed = 0.0;
          nextZeroThirty = null;
          nextZeroSixty = null;
          nextEighth = null;
          nextQuarter = null;
          nextDistance = 0.0;
          _sprintStartedAt = null;
          _stopUiTickTimer();
        } else if (_sprintStartedAt != null) {
          final elapsedAfter100 =
              ts.difference(_sprintStartedAt!).inMilliseconds / 1000.0;
          if (elapsedAfter100 <= maxValidSprintSec &&
              (nextQuarter == null ||
                  nextDistance < state.targetDistanceMeters)) {
            nextDistance = accumulateDistance(
              nextDistance,
              _sprintStartedAt!,
              nextZeroThirty,
            );
          }
        }
      case ZeroToHundredPhase.armedReady:
        if (safeSpeed > launchStartThresholdKmh) {
          nextPhase = ZeroToHundredPhase.running;
          _sprintStartedAt = ts;
          nextElapsed = 0.0;
          nextZeroThirty = null;
          nextZeroSixty = null;
          nextEighth = null;
          nextQuarter = null;
          nextDistance = 0.0;
          if (safeSpeed >= 30.0) {
            nextZeroThirty = 0.0;
          }
          _startUiTickTimer();
        }
      case ZeroToHundredPhase.running:
        final started = _sprintStartedAt;
        if (started == null) {
          nextPhase = safeSpeed <= armStopThresholdKmh
              ? ZeroToHundredPhase.armedReady
              : ZeroToHundredPhase.waitingForStop;
          _stopUiTickTimer();
          break;
        }
        final elapsed = ts.difference(started).inMilliseconds / 1000.0;
        if (safeSpeed <= armStopThresholdKmh && elapsed >= 0.8) {
          nextPhase = ZeroToHundredPhase.armedReady;
          nextElapsed = 0.0;
          nextZeroThirty = null;
          nextZeroSixty = null;
          nextEighth = null;
          nextQuarter = null;
          nextDistance = 0.0;
          _sprintStartedAt = null;
          _stopUiTickTimer();
          break;
        }
        if (elapsed > maxValidSprintSec) {
          nextPhase = ZeroToHundredPhase.waitingForStop;
          nextElapsed = 0.0;
          nextZeroThirty = null;
          nextEighth = null;
          nextQuarter = null;
          nextDistance = 0.0;
          _sprintStartedAt = null;
          _stopUiTickTimer();
          break;
        }
        nextElapsed = elapsed;
        nextDistance =
            accumulateDistance(nextDistance, started, nextZeroThirty);
        if (nextZeroThirty == null && safeSpeed >= 30.0) {
          nextZeroThirty = double.parse(elapsed.toStringAsFixed(2));
        }
        if (nextZeroSixty == null && safeSpeed >= 60.0) {
          nextZeroSixty = double.parse(elapsed.toStringAsFixed(2));
        }
        if (safeSpeed >= 100.0) {
          _stopUiTickTimer();
          if (elapsed >= minValidSprintSec && elapsed <= maxValidSprintSec) {
            final rounded = double.parse(elapsed.toStringAsFixed(2));
            nextElapsed = rounded;
            nextLast = rounded;
            nextPhase = ZeroToHundredPhase.completed;
            if (nextBest == null || rounded < nextBest) {
              nextBest = rounded;
              if (!isSimulator) {
                unawaited(_persistBest(rounded));
              }
            }
            ref
                .read(telemetrySessionStatsProvider.notifier)
                .recordZeroToHundredResult(
                  rounded,
                  maxSpeedKmh: safeSpeed.round(),
                );
          } else {
            _sprintStartedAt = null;
            nextPhase = ZeroToHundredPhase.waitingForStop;
            nextElapsed = 0.0;
          }
        }
    }

    _prevSpeedKmh = safeSpeed;
    _prevSampleAt = ts;

    state = state.copyWith(
      phase: nextPhase,
      liveSpeedKmh: safeSpeed,
      elapsedSec: nextElapsed,
      zeroToThirtySec: nextZeroThirty,
      clearZeroToThirty: nextZeroThirty == null,
      zeroToSixtySec: nextZeroSixty,
      clearZeroToSixty: nextZeroSixty == null,
      eighthMileSec: nextEighth,
      clearEighthMile: nextEighth == null,
      quarterMileSec: nextQuarter,
      clearQuarterMile: nextQuarter == null,
      runDistanceMeters: nextDistance,
      lastCompletedSec: nextLast,
      bestZeroToHundredSec: nextBest,
      usingObdSpeed: isObd,
    );
  }

  void setTargetDistanceMeters(double meters) {
    state = state.copyWith(targetDistanceMeters: meters.clamp(100.0, 1000.0));
  }

  void armManually() {
    if (state.liveSpeedKmh <= armStopThresholdKmh) {
      resetSprint();
    }
  }

  void resetSprint() {
    _sprintStartedAt = null;
    _prevSampleAt = null;
    _stopUiTickTimer();
    final isStopped = state.liveSpeedKmh <= armStopThresholdKmh;
    state = state.copyWith(
      phase: isStopped
          ? ZeroToHundredPhase.armedReady
          : ZeroToHundredPhase.waitingForStop,
      elapsedSec: 0.0,
      clearZeroToThirty: true,
      clearZeroToSixty: true,
      clearEighthMile: true,
      clearQuarterMile: true,
      runDistanceMeters: 0.0,
    );
  }
}

final zeroToHundredSprintProvider =
    NotifierProvider<ZeroToHundredSprintNotifier, ZeroToHundredSprintState>(
  ZeroToHundredSprintNotifier.new,
);

class TelemetrySessionStatsNotifier extends Notifier<TelemetrySessionStats> {
  DateTime? _lastOdoFrameTime;

  @override
  TelemetrySessionStats build() => const TelemetrySessionStats();

  void recordZeroToHundredResult(double elapsedSec, {int? maxSpeedKmh}) {
    final rounded = double.parse(elapsedSec.toStringAsFixed(2));
    final currentBest = state.bestZeroToHundredSec;
    final nextBest =
        (currentBest == null || rounded < currentBest) ? rounded : currentBest;
    final nextMaxSpeed =
        (maxSpeedKmh != null && maxSpeedKmh > state.maxSpeedKmh)
            ? maxSpeedKmh
            : state.maxSpeedKmh;
    state = state.copyWith(
      bestZeroToHundredSec: nextBest,
      maxSpeedKmh: nextMaxSpeed,
    );
  }

  void recordGpsSpeed(int speedKmh) {
    if (speedKmh > state.maxSpeedKmh) {
      state = state.copyWith(maxSpeedKmh: speedKmh);
    }
  }

  void recordFrame(ObdTelemetryFrame frame) {
    ref.read(zeroToHundredSprintProvider.notifier).ingestSpeedSample(
          frame.speedKmh.toDouble(),
          now: frame.timestamp,
          isObd: true,
          isSimulator: frame.isSimulator,
        );

    if (!frame.isSimulator && frame.speedKmh > 2) {
      if (_lastOdoFrameTime != null) {
        final dtSec =
            frame.timestamp.difference(_lastOdoFrameTime!).inMilliseconds /
                1000.0;
        if (dtSec > 0.05 && dtSec < 5.0) {
          final deltaKm = (frame.speedKmh * dtSec) / 3600.0;
          ref.read(fcmTopicsProvider.notifier).addDrivenDistanceKm(
                deltaKm,
                source: OdometerSource.obdSpeed,
                now: frame.timestamp,
              );
        }
      }
      _lastOdoFrameTime = frame.timestamp;
    } else if (!frame.isSimulator) {
      _lastOdoFrameTime = frame.timestamp;
    }

    if (!frame.isSimulator && frame.ecuOdometerKm != null) {
      ref.read(fcmTopicsProvider.notifier).syncOdometerFromEcuAbsolute(
            frame.ecuOdometerKm!,
            now: frame.timestamp,
          );
    }
    if (!frame.isSimulator && frame.ecuDistanceSinceClearKm != null) {
      ref.read(fcmTopicsProvider.notifier).ingestEcuDistanceSinceClearKm(
            frame.ecuDistanceSinceClearKm!,
            now: frame.timestamp,
          );
    }

    state = state.copyWith(
      peakRpm: frame.rpm > state.peakRpm ? frame.rpm : state.peakRpm,
      maxSpeedKmh: frame.speedKmh > state.maxSpeedKmh
          ? frame.speedKmh
          : state.maxSpeedKmh,
      maxCoolantTempC: frame.coolantTempC > state.maxCoolantTempC
          ? frame.coolantTempC
          : state.maxCoolantTempC,
      totalSamples: state.totalSamples + 1,
    );
  }

  void resetSessionStats() {
    state = const TelemetrySessionStats();
  }
}

final telemetrySessionStatsProvider =
    NotifierProvider<TelemetrySessionStatsNotifier, TelemetrySessionStats>(
  TelemetrySessionStatsNotifier.new,
);

class Sirius34DtcNotifier extends AsyncNotifier<List<Sirius34DtcFault>> {
  @override
  Future<List<Sirius34DtcFault>> build() async {
    final mode = ref.watch(obdConnectionModeProvider.select((s) => s.mode));
    if (mode == ObdConnectionMode.trackSimulator) {
      final ds = ref.read(obdConnectionModeProvider.notifier).activeDataSource;
      return ds.readSirius34DtcCodes();
    }
    return const <Sirius34DtcFault>[];
  }

  Future<void> scanDtcCodes() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final ds = ref.read(obdConnectionModeProvider.notifier).activeDataSource;
      return ds.readSirius34DtcCodes();
    });
  }

  Future<void> clearAllDtcCodes() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final ds = ref.read(obdConnectionModeProvider.notifier).activeDataSource;
      await ds.clearSirius34DtcCodes();
      return <Sirius34DtcFault>[];
    });
  }
}

final sirius34DtcProvider =
    AsyncNotifierProvider<Sirius34DtcNotifier, List<Sirius34DtcFault>>(
  Sirius34DtcNotifier.new,
);
