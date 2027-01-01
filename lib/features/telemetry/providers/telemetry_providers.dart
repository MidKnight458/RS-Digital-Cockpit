import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../cloud_sync_fcm/blackbox_realtime_service.dart';
import '../../cloud_sync_fcm/fcm_notification_service.dart';
import '../../settings/models/app_settings_models.dart';
import '../../settings/providers/app_settings_provider.dart';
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
  realElm327Usb,
  trackSimulator;

  bool get isRealAdapter => this != ObdConnectionMode.trackSimulator;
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

/// Dispositivo USB Serial detectado por Android USB Host (FTDI / vLinker FS, CH340, CP210x, PL2303)
class UsbObdDevice {
  final int deviceId;
  final String deviceName;
  final String? productName;
  final String? manufacturerName;
  final int vendorId;
  final int productId;
  final String driverName;
  final bool hasPermission;
  final String? serialNumber;

  const UsbObdDevice({
    required this.deviceId,
    required this.deviceName,
    this.productName,
    this.manufacturerName,
    required this.vendorId,
    required this.productId,
    required this.driverName,
    this.hasPermission = false,
    this.serialNumber,
  });

  String get displayName {
    final product = productName?.trim();
    if (product != null && product.isNotEmpty) return product;
    final manufacturer = manufacturerName?.trim();
    if (manufacturer != null && manufacturer.isNotEmpty) {
      return '$manufacturer ($driverName)';
    }
    return 'OBD2 USB ($driverName)';
  }

  String get vidPidHex =>
      '${vendorId.toRadixString(16).toUpperCase().padLeft(4, '0')}:'
      '${productId.toRadixString(16).toUpperCase().padLeft(4, '0')}';

  bool get looksLikeObdAdapter {
    final upper = '$displayName $driverName'.toUpperCase();
    return upper.contains('FTDI') ||
        upper.contains('VLINK') ||
        upper.contains('OBD') ||
        upper.contains('STN') ||
        upper.contains('CH34') ||
        upper.contains('CP210');
  }

  factory UsbObdDevice.fromChannelMap(Map<dynamic, dynamic> raw) {
    return UsbObdDevice(
      deviceId: (raw['deviceId'] as num?)?.toInt() ?? 0,
      deviceName: (raw['deviceName'] as String?) ?? '/dev/bus/usb',
      productName: raw['productName'] as String?,
      manufacturerName: raw['manufacturerName'] as String?,
      vendorId: (raw['vendorId'] as num?)?.toInt() ?? 0,
      productId: (raw['productId'] as num?)?.toInt() ?? 0,
      driverName: (raw['driverName'] as String?) ?? 'Serial',
      hasPermission: (raw['hasPermission'] as bool?) ?? false,
      serialNumber: raw['serialNumber'] as String?,
    );
  }
}

class ObdAdapterState {
  final bool ecuEnabled; // Switch ON/OFF maestro de ECU OBD2
  final ObdConnectionMode mode;
  final ObdTransportType transportType;
  final ObdLinkStatus linkStatus;
  final ObdPollingProfile activePollingProfile;
  final List<PairedBluetoothObdDevice> pairedDevices;
  final String? selectedMacAddress;
  final String? selectedDeviceName;
  final List<UsbObdDevice> usbDevices;
  final int? selectedUsbDeviceId;
  final String? selectedUsbDeviceName;
  final int? activeUsbBaudRate;
  final int? preferredUsbBaudRate;
  final bool usbTurboModeEnabled;
  final bool renaultNativeBlocksEnabled;
  final String? adapterChipId;
  final bool isStnAdapter;
  final int? activeStnP3Ms;
  final bool renaultNativeActive;
  final String? renaultActiveBlockId;
  final bool isScanningRenaultBlocks;
  final RenaultNativeScanResult? renaultScanResult;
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
    this.transportType = ObdTransportType.bluetooth,
    this.linkStatus = ObdLinkStatus.disconnected,
    this.activePollingProfile = ObdPollingProfile.rpmOnly,
    this.pairedDevices = const <PairedBluetoothObdDevice>[],
    this.selectedMacAddress,
    this.selectedDeviceName,
    this.usbDevices = const <UsbObdDevice>[],
    this.selectedUsbDeviceId,
    this.selectedUsbDeviceName,
    this.activeUsbBaudRate,
    this.preferredUsbBaudRate,
    this.usbTurboModeEnabled = true,
    this.renaultNativeBlocksEnabled = false,
    this.adapterChipId,
    this.isStnAdapter = false,
    this.activeStnP3Ms,
    this.renaultNativeActive = false,
    this.renaultActiveBlockId,
    this.isScanningRenaultBlocks = false,
    this.renaultScanResult,
    this.isConnecting = false,
    this.isConnected = false,
    this.reconnectAttempt = 0,
    this.statusText = 'Selecciona tu adaptador OBD2 en ECU',
    this.autoConnectEnabled = true,
    this.autoSaveOnEngineOff = true,
    this.lastAutoSaveSummary,
  });

  bool get isUsbTransport => transportType == ObdTransportType.usb;

  bool get isRealAdapterMode => mode.isRealAdapter;

  bool get canReconnect =>
      isRealAdapterMode &&
      (isUsbTransport
          ? (selectedUsbDeviceId != null || usbDevices.isNotEmpty)
          : selectedMacAddress != null);

  ObdAdapterState copyWith({
    bool? ecuEnabled,
    ObdConnectionMode? mode,
    ObdTransportType? transportType,
    ObdLinkStatus? linkStatus,
    ObdPollingProfile? activePollingProfile,
    List<PairedBluetoothObdDevice>? pairedDevices,
    String? selectedMacAddress,
    String? selectedDeviceName,
    List<UsbObdDevice>? usbDevices,
    int? selectedUsbDeviceId,
    bool clearSelectedUsbDevice = false,
    String? selectedUsbDeviceName,
    int? activeUsbBaudRate,
    bool clearActiveUsbBaud = false,
    int? preferredUsbBaudRate,
    bool clearPreferredUsbBaud = false,
    bool? usbTurboModeEnabled,
    bool? renaultNativeBlocksEnabled,
    String? adapterChipId,
    bool? isStnAdapter,
    int? activeStnP3Ms,
    bool? renaultNativeActive,
    String? renaultActiveBlockId,
    bool clearDiagnostics = false,
    bool? isScanningRenaultBlocks,
    RenaultNativeScanResult? renaultScanResult,
    bool clearRenaultScanResult = false,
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
      transportType: transportType ?? this.transportType,
      linkStatus: linkStatus ?? this.linkStatus,
      activePollingProfile: activePollingProfile ?? this.activePollingProfile,
      pairedDevices: pairedDevices ?? this.pairedDevices,
      selectedMacAddress: selectedMacAddress ?? this.selectedMacAddress,
      selectedDeviceName: selectedDeviceName ?? this.selectedDeviceName,
      usbDevices: usbDevices ?? this.usbDevices,
      selectedUsbDeviceId: clearSelectedUsbDevice
          ? null
          : (selectedUsbDeviceId ?? this.selectedUsbDeviceId),
      selectedUsbDeviceName: clearSelectedUsbDevice
          ? null
          : (selectedUsbDeviceName ?? this.selectedUsbDeviceName),
      activeUsbBaudRate: clearActiveUsbBaud
          ? null
          : (activeUsbBaudRate ?? this.activeUsbBaudRate),
      preferredUsbBaudRate: clearPreferredUsbBaud
          ? null
          : (preferredUsbBaudRate ?? this.preferredUsbBaudRate),
      usbTurboModeEnabled: usbTurboModeEnabled ?? this.usbTurboModeEnabled,
      renaultNativeBlocksEnabled:
          renaultNativeBlocksEnabled ?? this.renaultNativeBlocksEnabled,
      adapterChipId:
          clearDiagnostics ? null : (adapterChipId ?? this.adapterChipId),
      isStnAdapter:
          clearDiagnostics ? false : (isStnAdapter ?? this.isStnAdapter),
      activeStnP3Ms:
          clearDiagnostics ? null : (activeStnP3Ms ?? this.activeStnP3Ms),
      renaultNativeActive: clearDiagnostics
          ? false
          : (renaultNativeActive ?? this.renaultNativeActive),
      renaultActiveBlockId: clearDiagnostics
          ? null
          : (renaultActiveBlockId ?? this.renaultActiveBlockId),
      isScanningRenaultBlocks:
          isScanningRenaultBlocks ?? this.isScanningRenaultBlocks,
      renaultScanResult: clearRenaultScanResult
          ? null
          : (renaultScanResult ?? this.renaultScanResult),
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

/// Gestión reactiva del Adaptador OBD-II (USB Serial o Bluetooth RFCOMM) con Switch Maestro ON/OFF,
/// detección real de desconexión, reconexión automática ante caídas/timeouts y perfil K-Line dinámico.
class ObdConnectionModeNotifier extends Notifier<ObdAdapterState> {
  static const MethodChannel _rfcommChannel =
      MethodChannel('com.renaultsport.clio172/rfcomm');
  static const MethodChannel _usbChannel =
      MethodChannel('com.renaultsport.clio172/obd_usb');
  static const MethodChannel _launcherChannel =
      MethodChannel('com.renaultsport.clio172/launcher');
  static const String _savedMacKey = 'rs_obd_saved_mac';
  static const String _savedNameKey = 'rs_obd_saved_name';
  static const String _savedEcuEnabledKey = 'rs_ecu_bt_enabled';
  static const String _savedAutoConnectKey = 'rs_obd_auto_connect';
  static const String _savedAutoSaveKey = 'rs_blackbox_auto_save';
  static const String _savedTransportKey = 'rs_obd_transport_type';
  static const String _savedUsbBaudKey = 'rs_obd_usb_baud';
  static const String _savedUsbTurboKey = 'rs_obd_usb_turbo';
  static const String _savedRenaultNativeKey = 'rs_obd_renault_native_blocks';
  static const String _savedRenaultCustomProfileKey =
      'rs_obd_renault_custom_profile';

  @visibleForTesting
  static Duration usbWatchInterval = const Duration(seconds: 3);

  late final RealElm327BluetoothDataSource _realDataSource;
  late final Clio172TrackSimulatorDataSource _simulatorDataSource;
  StreamSubscription<ObdLinkStatus>? _realLinkSub;
  Timer? _autoReconnectTimer;
  Timer? _usbPresenceWatchTimer;
  Future<void>? _initialLoadFuture;
  int _connectAttemptId = 0;
  ObdLinkStatus _previousRealLinkStatus = ObdLinkStatus.disconnected;
  bool _sessionAutoSavedForCurrentRun = false;
  bool _hasUserConfigMutation = false;
  bool _usbPermissionDeniedUntilManual = false;
  bool _disposed = false;

  @override
  ObdAdapterState build() {
    _disposed = false;
    _realDataSource = RealElm327BluetoothDataSource();
    _simulatorDataSource = Clio172TrackSimulatorDataSource();

    _realLinkSub = _realDataSource.linkStatusStream.listen(_onRealLinkStatus);
    _usbChannel.setMethodCallHandler(_handleUsbNativeCallback);

    ref.onDispose(() {
      _disposed = true;
      _connectAttemptId++;
      _cancelAutoReconnect();
      _stopUsbPresenceWatcher();
      _realLinkSub?.cancel();
      _usbChannel.setMethodCallHandler(null);
      _realDataSource.disconnect();
      _simulatorDataSource.disconnect();
    });

    _initialLoadFuture = _loadSavedAdapterAndScan();
    return ObdAdapterState(
      statusText: AppL10n.pickSystem(
        'Selecciona tu adaptador OBD2 en ECU',
        'Select your OBD2 adapter in ECU',
      ),
    );
  }

  Future<dynamic> _handleUsbNativeCallback(MethodCall call) async {
    if (call.method == 'onUsbDevicesChanged') {
      final args = call.arguments;
      final event = args is Map ? (args['event'] as String? ?? '') : '';
      final deviceId = args is Map ? (args['deviceId'] as num?)?.toInt() : null;
      await _onUsbHardwareEvent(event, deviceId);
    }
    return null;
  }

  Future<void> _onUsbHardwareEvent(String event, int? deviceId) async {
    await scanUsbDevices();
    if (_disposed ||
        !state.ecuEnabled ||
        !state.isUsbTransport ||
        !state.mode.isRealAdapter) {
      return;
    }

    if (event == 'attached') {
      if (deviceId != null &&
          !state.usbDevices.any((d) => d.deviceId == deviceId)) {
        return;
      }
      _usbPermissionDeniedUntilManual = false;
      if (state.autoConnectEnabled &&
          !state.isConnected &&
          !state.isConnecting &&
          state.usbDevices.isNotEmpty) {
        final target = deviceId != null
            ? state.usbDevices.where((d) => d.deviceId == deviceId).firstOrNull
            : null;
        final chosen = target ?? state.usbDevices.first;
        await connectToUsbAdapter(
          deviceId: chosen.deviceId,
          deviceName: chosen.displayName,
          baudRate: state.preferredUsbBaudRate,
        );
      }
    } else if (event == 'detached') {
      final isSelectedDetached =
          deviceId != null && state.selectedUsbDeviceId == deviceId;
      if (isSelectedDetached || state.usbDevices.isEmpty) {
        _cancelAutoReconnect();
        state = state.copyWith(
          linkStatus: ObdLinkStatus.disconnected,
          isConnecting: false,
          isConnected: false,
          reconnectAttempt: 0,
          clearActiveUsbBaud: true,
          clearDiagnostics: true,
          statusText: AppL10n.pickSystem(
            'Adaptador USB OBD2 desconectado',
            'USB OBD2 adapter unplugged',
          ),
        );
        _syncUsbPresenceWatcher();
      }
    }
  }

  ObdDataSource get activeDataSource =>
      state.mode == ObdConnectionMode.trackSimulator
          ? _simulatorDataSource
          : _realDataSource;

  void updatePollingProfile(
    ObdPollingProfile profile, {
    required bool includeExtendedPids,
    Set<String> extraPriorityPids = const <String>{},
  }) {
    _realDataSource.setPollingProfile(
      profile,
      includeExtendedPids: includeExtendedPids,
      extraPriorityPids: extraPriorityPids,
    );
    _simulatorDataSource.setPollingProfile(
      profile,
      includeExtendedPids: includeExtendedPids,
      extraPriorityPids: extraPriorityPids,
    );
    if (state.activePollingProfile != profile) {
      state = state.copyWith(activePollingProfile: profile);
    }
  }

  void _onRealLinkStatus(ObdLinkStatus linkStatus) {
    final previousStatus = _previousRealLinkStatus;
    _previousRealLinkStatus = linkStatus;

    if (!state.ecuEnabled || !state.mode.isRealAdapter) {
      return;
    }

    final devName = state.isUsbTransport
        ? (state.selectedUsbDeviceName ?? 'OBD2 USB')
        : (state.selectedDeviceName ?? 'ELM327');
    switch (linkStatus) {
      case ObdLinkStatus.connectedEcuReady:
        _cancelAutoReconnect();
        _stopUsbPresenceWatcher();
        _sessionAutoSavedForCurrentRun = false;
        final usbBaud = _realDataSource.activeUsbBaudRate;
        state = state.copyWith(
          linkStatus: linkStatus,
          isConnecting: false,
          isConnected: true,
          reconnectAttempt: 0,
          activeUsbBaudRate: usbBaud,
          adapterChipId: _realDataSource.adapterChipId,
          isStnAdapter: _realDataSource.isStnAdapter,
          activeStnP3Ms: _realDataSource.activeStnP3Ms,
          renaultNativeActive: _realDataSource.isRenaultNativeActive,
          renaultActiveBlockId: _realDataSource.activeRenaultBlockId,
          statusText: state.isUsbTransport && usbBaud != null
              ? AppL10n.pickSystem(
                  '$devName conectado ($usbBaud bps • KWP2000)',
                  '$devName connected ($usbBaud bps • KWP2000)',
                )
              : AppL10n.pickSystem(
                  'Conectado a $devName (KWP2000 10.4 kbps)',
                  'Connected to $devName (KWP2000 10.4 kbps)',
                ),
        );
      case ObdLinkStatus.adapterConnectedEcuWaiting:
        _cancelAutoReconnect();
        _stopUsbPresenceWatcher();
        state = state.copyWith(
          linkStatus: linkStatus,
          isConnecting: false,
          isConnected: false,
          reconnectAttempt: 0,
          activeUsbBaudRate: _realDataSource.activeUsbBaudRate,
          adapterChipId: _realDataSource.adapterChipId,
          isStnAdapter: _realDataSource.isStnAdapter,
          activeStnP3Ms: _realDataSource.activeStnP3Ms,
          renaultNativeActive: _realDataSource.isRenaultNativeActive,
          renaultActiveBlockId: _realDataSource.activeRenaultBlockId,
          statusText: AppL10n.pickSystem(
            '$devName enlazado • Esperando contacto del vehículo (ECU)...',
            '$devName ready • Waiting for vehicle ignition (ECU)...',
          ),
        );
        if (previousStatus == ObdLinkStatus.connectedEcuReady &&
            state.autoSaveOnEngineOff &&
            !_sessionAutoSavedForCurrentRun) {
          unawaited(_tryAutoSaveSessionToBlackbox());
        }
      case ObdLinkStatus.reconnecting:
        if (state.isUsbTransport &&
            state.usbDevices.isEmpty &&
            state.selectedUsbDeviceId == null) {
          state = state.copyWith(
            linkStatus: ObdLinkStatus.disconnected,
            isConnecting: false,
            isConnected: false,
            clearActiveUsbBaud: true,
            statusText: AppL10n.pickSystem(
              'Adaptador USB OBD2 desconectado',
              'USB OBD2 adapter unplugged',
            ),
          );
          _syncUsbPresenceWatcher();
          return;
        }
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
    } catch (_) {}
  }

  void _cancelAutoReconnect() {
    _autoReconnectTimer?.cancel();
    _autoReconnectTimer = null;
  }

  void _stopUsbPresenceWatcher() {
    _usbPresenceWatchTimer?.cancel();
    _usbPresenceWatchTimer = null;
  }

  void _syncUsbPresenceWatcher() {
    if (_disposed) {
      _stopUsbPresenceWatcher();
      return;
    }
    final shouldWatch = state.ecuEnabled &&
        state.autoConnectEnabled &&
        state.isUsbTransport &&
        state.mode.isRealAdapter &&
        !state.isConnected &&
        !state.isConnecting &&
        state.linkStatus == ObdLinkStatus.disconnected &&
        !_usbPermissionDeniedUntilManual;
    if (!shouldWatch) {
      _stopUsbPresenceWatcher();
      return;
    }
    if (_usbPresenceWatchTimer != null && _usbPresenceWatchTimer!.isActive) {
      return;
    }
    _usbPresenceWatchTimer = Timer.periodic(usbWatchInterval, (_) async {
      if (_disposed ||
          !state.ecuEnabled ||
          !state.autoConnectEnabled ||
          !state.isUsbTransport ||
          !state.mode.isRealAdapter ||
          state.isConnected ||
          state.isConnecting ||
          state.linkStatus != ObdLinkStatus.disconnected ||
          _usbPermissionDeniedUntilManual) {
        _stopUsbPresenceWatcher();
        return;
      }
      await scanUsbDevices();
      if (_disposed ||
          !state.ecuEnabled ||
          !state.autoConnectEnabled ||
          !state.isUsbTransport ||
          !state.mode.isRealAdapter ||
          state.isConnected ||
          state.isConnecting ||
          state.linkStatus != ObdLinkStatus.disconnected ||
          _usbPermissionDeniedUntilManual) {
        _stopUsbPresenceWatcher();
        return;
      }
      if (state.usbDevices.isNotEmpty) {
        _stopUsbPresenceWatcher();
        final chosen = state.usbDevices.first;
        await connectToUsbAdapter(
          deviceId: chosen.deviceId,
          deviceName: chosen.displayName,
          baudRate: state.preferredUsbBaudRate,
          isAutoRetry: true,
        );
      }
    });
  }

  void _scheduleAutoReconnect() {
    if (!state.ecuEnabled || !state.mode.isRealAdapter) {
      return;
    }
    if (state.isUsbTransport) {
      if (state.usbDevices.isEmpty && state.selectedUsbDeviceId == null) return;
    } else {
      if (state.selectedMacAddress == null) return;
    }
    if (_autoReconnectTimer != null && _autoReconnectTimer!.isActive) return;

    final nextAttempt = state.reconnectAttempt + 1;
    final delaySec = switch (nextAttempt) {
      1 => 4,
      2 => 6,
      3 => 8,
      _ => 10,
    };

    final devName = state.isUsbTransport
        ? (state.selectedUsbDeviceName ?? 'OBD2 USB')
        : (state.selectedDeviceName ?? 'ELM327');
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

    _autoReconnectTimer = Timer(Duration(seconds: delaySec), () async {
      _autoReconnectTimer = null;
      if (!state.ecuEnabled || !state.mode.isRealAdapter || state.isConnected) {
        return;
      }
      if (state.isUsbTransport) {
        await scanUsbDevices();
        if (!state.ecuEnabled ||
            !state.isUsbTransport ||
            !state.mode.isRealAdapter ||
            state.isConnected) {
          return;
        }
        if (state.usbDevices.isEmpty && state.selectedUsbDeviceId == null) {
          return;
        }
        final chosen = state.selectedUsbDeviceId != null
            ? (state.usbDevices
                    .where((d) => d.deviceId == state.selectedUsbDeviceId)
                    .firstOrNull ??
                state.usbDevices.firstOrNull)
            : state.usbDevices.firstOrNull;
        await connectToUsbAdapter(
          deviceId: chosen?.deviceId ?? state.selectedUsbDeviceId,
          deviceName: chosen?.displayName ?? state.selectedUsbDeviceName,
          baudRate: state.preferredUsbBaudRate,
          isAutoRetry: true,
        );
      } else {
        if (state.selectedMacAddress == null) return;
        await connectToBluetoothAdapter(
          macAddress: state.selectedMacAddress!,
          deviceName: state.selectedDeviceName ?? 'ELM327 OBD-II',
          isAutoRetry: true,
        );
      }
    });
  }

  Future<void> _loadSavedAdapterAndScan() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_hasUserConfigMutation) return;
      final ecuEnabled = prefs.getBool(_savedEcuEnabledKey) ?? true;
      final autoConnect = prefs.getBool(_savedAutoConnectKey) ?? true;
      final autoSave = prefs.getBool(_savedAutoSaveKey) ?? true;
      final savedMac = prefs.getString(_savedMacKey);
      final savedName = prefs.getString(_savedNameKey);
      final rawTransport =
          ObdTransportType.fromId(prefs.getString(_savedTransportKey));
      final savedTransport = rawTransport == ObdTransportType.wifi
          ? ObdTransportType.bluetooth
          : rawTransport;
      final rawBaud = prefs.getInt(_savedUsbBaudKey);
      final savedBaud = (rawBaud != null && rawBaud > 0) ? rawBaud : null;
      final usbTurbo = prefs.getBool(_savedUsbTurboKey) ?? true;
      final renaultNative = prefs.getBool(_savedRenaultNativeKey) ?? false;
      final customProfileJson = prefs.getString(_savedRenaultCustomProfileKey);
      final customProfile =
          RenaultKwpRegistry.parseCustomProfileJson(customProfileJson);

      _realDataSource.setUsbTurboEnabled(usbTurbo);
      _realDataSource.setCustomRenaultProfile(customProfile);
      _realDataSource.setRenaultNativeBlocksEnabled(renaultNative);

      state = state.copyWith(
        ecuEnabled: ecuEnabled,
        autoConnectEnabled: autoConnect,
        autoSaveOnEngineOff: autoSave,
        transportType: savedTransport,
        mode: savedTransport == ObdTransportType.usb
            ? ObdConnectionMode.realElm327Usb
            : ObdConnectionMode.realElm327Bluetooth,
        preferredUsbBaudRate: savedBaud,
        clearPreferredUsbBaud: savedBaud == null,
        usbTurboModeEnabled: usbTurbo,
        renaultNativeBlocksEnabled: renaultNative,
        selectedMacAddress: savedMac,
        selectedDeviceName:
            savedName ?? (savedMac != null ? 'ELM327 OBD-II' : null),
        statusText: ecuEnabled
            ? state.statusText
            : AppL10n.pickSystem(
                'ECU OBD2 apagado',
                'OBD2 ECU off',
              ),
      );

      if (!ecuEnabled) return;

      if (savedTransport == ObdTransportType.usb) {
        await scanUsbDevices();
        if (_disposed ||
            !state.ecuEnabled ||
            !autoConnect ||
            _connectAttemptId != 0) {
          return;
        }
        if (state.usbDevices.isNotEmpty) {
          final firstUsb = state.usbDevices.first;
          await connectToUsbAdapter(
            deviceId: firstUsb.deviceId,
            deviceName: firstUsb.displayName,
            baudRate: savedBaud,
          );
        } else {
          _syncUsbPresenceWatcher();
        }
      } else {
        await scanPairedBluetoothDevices();
        if (!state.ecuEnabled || !autoConnect || _connectAttemptId != 0) return;

        if (savedMac != null) {
          await connectToBluetoothAdapter(
            macAddress: savedMac,
            deviceName: savedName ?? 'ELM327 OBD-II',
          );
        } else {
          final firstObd = state.pairedDevices
              .where((d) => d.looksLikeObdAdapter)
              .firstOrNull;
          if (firstObd != null) {
            await connectToBluetoothAdapter(
              macAddress: firstObd.macAddress,
              deviceName: firstObd.name,
            );
          }
        }
      }
    } catch (_) {}
  }

  Future<void> setTransportType(ObdTransportType next) async {
    if (next == ObdTransportType.wifi) {
      return;
    }

    _hasUserConfigMutation = true;
    final switchAttemptId = ++_connectAttemptId;
    _cancelAutoReconnect();

    if (next == state.transportType && state.mode.isRealAdapter) {
      if (next == ObdTransportType.usb) {
        await scanUsbDevices();
      } else {
        await scanPairedBluetoothDevices();
      }
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_savedTransportKey, next.id);
    } catch (_) {}

    await _simulatorDataSource.disconnect();
    if (_realDataSource.currentLinkStatus != ObdLinkStatus.disconnected) {
      await _realDataSource.disconnect();
    }

    if (_connectAttemptId != switchAttemptId) return;

    final nextMode = next == ObdTransportType.usb
        ? ObdConnectionMode.realElm327Usb
        : ObdConnectionMode.realElm327Bluetooth;

    state = state.copyWith(
      transportType: next,
      mode: nextMode,
      linkStatus: ObdLinkStatus.disconnected,
      isConnecting: false,
      isConnected: false,
      reconnectAttempt: 0,
      clearActiveUsbBaud: true,
      statusText: !state.ecuEnabled
          ? AppL10n.pickSystem('ECU OBD2 apagado', 'OBD2 ECU off')
          : (next == ObdTransportType.usb
              ? AppL10n.pickSystem(
                  'Modo USB Serial activo. Buscando adaptador OBD2...',
                  'USB Serial mode active. Scanning for OBD2 adapter...',
                )
              : AppL10n.pickSystem(
                  'Modo Bluetooth activo. Buscando adaptadores vinculados...',
                  'Bluetooth mode active. Scanning paired adapters...',
                )),
    );

    if (!state.ecuEnabled) return;

    if (next == ObdTransportType.usb) {
      _usbPermissionDeniedUntilManual = false;
      await scanUsbDevices();
      if (_disposed ||
          _connectAttemptId != switchAttemptId ||
          !state.ecuEnabled) {
        return;
      }
      if (state.autoConnectEnabled && state.usbDevices.isNotEmpty) {
        final firstUsb = state.usbDevices.first;
        await connectToUsbAdapter(
          deviceId: firstUsb.deviceId,
          deviceName: firstUsb.displayName,
          baudRate: state.preferredUsbBaudRate,
        );
      } else if (state.autoConnectEnabled) {
        _syncUsbPresenceWatcher();
      }
    } else {
      _stopUsbPresenceWatcher();
      await scanPairedBluetoothDevices();
      if (_connectAttemptId != switchAttemptId || !state.ecuEnabled) return;
      if (state.autoConnectEnabled) {
        if (state.selectedMacAddress != null) {
          await connectToBluetoothAdapter(
            macAddress: state.selectedMacAddress!,
            deviceName: state.selectedDeviceName ?? 'ELM327 OBD-II',
          );
        } else {
          final firstObd = state.pairedDevices
              .where((d) => d.looksLikeObdAdapter)
              .firstOrNull;
          if (firstObd != null) {
            await connectToBluetoothAdapter(
              macAddress: firstObd.macAddress,
              deviceName: firstObd.name,
            );
          }
        }
      }
    }
  }

  Future<void> setPreferredUsbBaudRate(int? baudRate) async {
    _hasUserConfigMutation = true;
    final normalized = (baudRate != null && baudRate > 0) ? baudRate : null;
    state = state.copyWith(
      preferredUsbBaudRate: normalized,
      clearPreferredUsbBaud: normalized == null,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      if (normalized == null) {
        await prefs.remove(_savedUsbBaudKey);
      } else {
        await prefs.setInt(_savedUsbBaudKey, normalized);
      }
    } catch (_) {}
  }

  Future<void> setUsbTurboModeEnabled(bool enabled) async {
    _hasUserConfigMutation = true;
    _realDataSource.setUsbTurboEnabled(enabled);
    state = state.copyWith(usbTurboModeEnabled: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedUsbTurboKey, enabled);
    } catch (_) {}
  }

  Future<void> setRenaultNativeBlocksEnabled(bool enabled) async {
    _hasUserConfigMutation = true;
    _realDataSource.setRenaultNativeBlocksEnabled(enabled);
    state = state.copyWith(
      renaultNativeBlocksEnabled: enabled,
      renaultNativeActive:
          enabled ? _realDataSource.isRenaultNativeActive : false,
      renaultActiveBlockId:
          enabled ? _realDataSource.activeRenaultBlockId : null,
      clearDiagnostics: !enabled && !state.isConnected,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedRenaultNativeKey, enabled);
    } catch (_) {}
  }

  Future<void> setCustomRenaultProfileJson(String? rawJson) async {
    _hasUserConfigMutation = true;
    final parsed = RenaultKwpRegistry.parseCustomProfileJson(rawJson);
    _realDataSource.setCustomRenaultProfile(parsed);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (parsed == null || rawJson == null || rawJson.trim().isEmpty) {
        await prefs.remove(_savedRenaultCustomProfileKey);
      } else {
        await prefs.setString(_savedRenaultCustomProfileKey, rawJson.trim());
      }
    } catch (_) {}
  }

  Future<RenaultNativeScanResult?> scanRenaultNativeBlocks() async {
    if (state.isScanningRenaultBlocks) {
      return state.renaultScanResult;
    }
    state = state.copyWith(isScanningRenaultBlocks: true);
    try {
      final result = await activeDataSource.scanRenaultNativeBlocks();
      state = state.copyWith(
        isScanningRenaultBlocks: false,
        renaultScanResult: result,
        renaultNativeActive: state.mode.isRealAdapter
            ? _realDataSource.isRenaultNativeActive
            : false,
        renaultActiveBlockId: state.mode.isRealAdapter
            ? _realDataSource.activeRenaultBlockId
            : null,
      );
      return result;
    } catch (e) {
      final errResult = RenaultNativeScanResult(
        scannedAt: DateTime.now(),
        summaryText: 'Error durante el escaneo 21xx: $e',
      );
      state = state.copyWith(
        isScanningRenaultBlocks: false,
        renaultScanResult: errResult,
      );
      return errResult;
    }
  }

  Future<void> scanUsbDevices() async {
    try {
      final rawList =
          await _usbChannel.invokeMethod<List<dynamic>>('listDevices');
      if (_disposed || rawList == null) return;

      final devices = rawList
          .whereType<Map<dynamic, dynamic>>()
          .map(UsbObdDevice.fromChannelMap)
          .toList();

      final matched = state.selectedUsbDeviceId != null
          ? (devices
                  .where((d) => d.deviceId == state.selectedUsbDeviceId)
                  .firstOrNull ??
              devices.firstOrNull)
          : devices.firstOrNull;

      state = state.copyWith(
        usbDevices: devices,
        selectedUsbDeviceId: matched?.deviceId,
        selectedUsbDeviceName: matched?.displayName,
        clearSelectedUsbDevice: devices.isEmpty,
        statusText:
            state.isConnected || state.isConnecting || !state.isUsbTransport
                ? state.statusText
                : (devices.isEmpty
                    ? AppL10n.pickSystem(
                        'Conecta tu adaptador USB OBD2 por cable OTG / Host',
                        'Plug in your USB OBD2 adapter via USB Host / OTG',
                      )
                    : AppL10n.pickSystem(
                        '${devices.length} adaptador(es) USB OBD2 detectado(s)',
                        '${devices.length} USB OBD2 adapter(s) detected',
                      )),
      );
    } catch (_) {
      if (!state.isConnected && !state.isConnecting && state.isUsbTransport) {
        state = state.copyWith(
          statusText: AppL10n.pickSystem(
            'No se pudo consultar dispositivos USB Host',
            'Unable to query Android USB Host devices',
          ),
        );
      }
    }
  }

  Future<void> onAppResumed() async {
    try {
      await _initialLoadFuture;
    } catch (_) {}
    if (_disposed) return;
    _usbPermissionDeniedUntilManual = false;
    if (!state.ecuEnabled ||
        !state.autoConnectEnabled ||
        !state.mode.isRealAdapter ||
        state.isConnecting ||
        state.isConnected) {
      return;
    }
    if (state.isUsbTransport) {
      await scanUsbDevices();
      if (_disposed) return;
    }
    if ((state.linkStatus == ObdLinkStatus.disconnected ||
            state.linkStatus == ObdLinkStatus.reconnecting) &&
        state.canReconnect) {
      await reconnectNow();
    } else if (state.isUsbTransport &&
        state.linkStatus == ObdLinkStatus.disconnected) {
      _syncUsbPresenceWatcher();
    }
  }

  /// Switch Maestro ON / OFF de la ECU OBD2 (Bluetooth / USB)
  Future<void> setEcuEnabled(bool enabled) async {
    _hasUserConfigMutation = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedEcuEnabledKey, enabled);
    } catch (_) {}

    if (!enabled) {
      _connectAttemptId++;
      _cancelAutoReconnect();
      _stopUsbPresenceWatcher();
      state = state.copyWith(
        ecuEnabled: false,
        mode: state.isUsbTransport
            ? ObdConnectionMode.realElm327Usb
            : ObdConnectionMode.realElm327Bluetooth,
        linkStatus: ObdLinkStatus.disconnected,
        isConnecting: false,
        isConnected: false,
        reconnectAttempt: 0,
        clearActiveUsbBaud: true,
        clearDiagnostics: true,
        statusText: state.isUsbTransport
            ? AppL10n.pickSystem(
                'ECU OBD2 apagado (puerto USB desconectado)',
                'OBD2 ECU off (USB port disconnected)',
              )
            : AppL10n.pickSystem(
                'ECU OBD2 apagado (sin interferencia con audio BT)',
                'OBD2 ECU off (no BT audio interference)',
              ),
      );
      await _realDataSource.disconnect();
      await _simulatorDataSource.disconnect();
      return;
    }

    state = state.copyWith(
      ecuEnabled: true,
      mode: state.isUsbTransport
          ? ObdConnectionMode.realElm327Usb
          : ObdConnectionMode.realElm327Bluetooth,
      linkStatus: ObdLinkStatus.disconnected,
      isConnecting: false,
      reconnectAttempt: 0,
      statusText: AppL10n.pickSystem(
        'ECU activada. Buscando adaptador OBD2...',
        'ECU enabled. Scanning for OBD2 adapter...',
      ),
    );
    if (state.isUsbTransport) {
      _usbPermissionDeniedUntilManual = false;
      await scanUsbDevices();
      if (_disposed || !state.ecuEnabled) return;
      if (state.usbDevices.isNotEmpty) {
        final chosen = state.selectedUsbDeviceId != null
            ? (state.usbDevices
                    .where((d) => d.deviceId == state.selectedUsbDeviceId)
                    .firstOrNull ??
                state.usbDevices.first)
            : state.usbDevices.first;
        await connectToUsbAdapter(
          deviceId: chosen.deviceId,
          deviceName: chosen.displayName,
          baudRate: state.preferredUsbBaudRate,
        );
      } else {
        _syncUsbPresenceWatcher();
      }
    } else {
      _stopUsbPresenceWatcher();
      await scanPairedBluetoothDevices();
      if (state.ecuEnabled && state.selectedMacAddress != null) {
        await connectToBluetoothAdapter(
          macAddress: state.selectedMacAddress!,
          deviceName: state.selectedDeviceName ?? 'ELM327 OBD-II',
        );
      }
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
    _stopUsbPresenceWatcher();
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

  Future<void> setAutoConnectEnabled(bool enabled) async {
    _hasUserConfigMutation = true;
    state = state.copyWith(autoConnectEnabled: enabled);
    if (enabled) {
      _usbPermissionDeniedUntilManual = false;
      _syncUsbPresenceWatcher();
    } else {
      _stopUsbPresenceWatcher();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedAutoConnectKey, enabled);
    } catch (_) {}
  }

  Future<void> setAutoSaveOnEngineOff(bool enabled) async {
    _hasUserConfigMutation = true;
    state = state.copyWith(autoSaveOnEngineOff: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedAutoSaveKey, enabled);
    } catch (_) {}
  }

  Future<void> reconnectNow() async {
    if (!state.ecuEnabled || !state.mode.isRealAdapter) {
      return;
    }
    state = state.copyWith(reconnectAttempt: 0);
    if (state.isUsbTransport) {
      _usbPermissionDeniedUntilManual = false;
      _stopUsbPresenceWatcher();
      await scanUsbDevices();
      if (_disposed || !state.ecuEnabled) return;
      final chosen = state.selectedUsbDeviceId != null
          ? (state.usbDevices
                  .where((d) => d.deviceId == state.selectedUsbDeviceId)
                  .firstOrNull ??
              state.usbDevices.firstOrNull)
          : state.usbDevices.firstOrNull;
      await connectToUsbAdapter(
        deviceId: chosen?.deviceId ?? state.selectedUsbDeviceId,
        deviceName: chosen?.displayName ?? state.selectedUsbDeviceName,
        baudRate: state.preferredUsbBaudRate,
      );
    } else if (state.selectedMacAddress != null) {
      await connectToBluetoothAdapter(
        macAddress: state.selectedMacAddress!,
        deviceName: state.selectedDeviceName ?? 'ELM327 OBD-II',
      );
    }
  }

  Future<void> connectToUsbAdapter({
    int? deviceId,
    String? deviceName,
    int? baudRate,
    bool isAutoRetry = false,
  }) async {
    _hasUserConfigMutation = true;
    final attemptId = ++_connectAttemptId;
    _cancelAutoReconnect();
    _stopUsbPresenceWatcher();
    if (!isAutoRetry) {
      _usbPermissionDeniedUntilManual = false;
    }

    final matched = deviceId != null
        ? state.usbDevices.where((d) => d.deviceId == deviceId).firstOrNull
        : state.usbDevices.firstOrNull;
    final resolvedDeviceId = deviceId ?? matched?.deviceId;
    final resolvedName = (deviceName != null && deviceName.trim().isNotEmpty)
        ? deviceName.trim()
        : (matched?.displayName ?? 'OBD2 USB');
    final resolvedBaud = baudRate ?? state.preferredUsbBaudRate;

    state = state.copyWith(
      ecuEnabled: true,
      transportType: ObdTransportType.usb,
      mode: ObdConnectionMode.realElm327Usb,
      linkStatus: ObdLinkStatus.connecting,
      selectedUsbDeviceId: resolvedDeviceId,
      selectedUsbDeviceName: resolvedName,
      clearActiveUsbBaud: true,
      clearDiagnostics: true,
      isConnecting: true,
      isConnected: false,
      reconnectAttempt: isAutoRetry ? state.reconnectAttempt : 0,
      statusText: isAutoRetry
          ? AppL10n.pickSystem(
              'Reconectando USB ($resolvedName)...',
              'Reconnecting USB ($resolvedName)...',
            )
          : AppL10n.pickSystem(
              'Conectando por USB a $resolvedName...',
              'Connecting over USB to $resolvedName...',
            ),
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_savedEcuEnabledKey, true);
      await prefs.setString(_savedTransportKey, ObdTransportType.usb.id);
    } catch (_) {}

    await _simulatorDataSource.disconnect();
    if (_realDataSource.currentLinkStatus != ObdLinkStatus.disconnected ||
        _realDataSource.activeTransport != ObdTransportType.usb) {
      await _realDataSource.disconnect();
    }

    if (attemptId != _connectAttemptId) return;

    try {
      await _realDataSource.connectUsb(
        deviceId: resolvedDeviceId,
        deviceLabel: resolvedName,
        baudRate: resolvedBaud,
      );

      if (attemptId != _connectAttemptId) return;

      if (!state.ecuEnabled || state.mode != ObdConnectionMode.realElm327Usb) {
        await _realDataSource.disconnect();
        return;
      }

      final liveStatus = _realDataSource.currentLinkStatus;
      final activeBaud = _realDataSource.activeUsbBaudRate;
      if (liveStatus == ObdLinkStatus.connectedEcuReady) {
        state = state.copyWith(
          linkStatus: liveStatus,
          isConnecting: false,
          isConnected: true,
          reconnectAttempt: 0,
          activeUsbBaudRate: activeBaud,
          adapterChipId: _realDataSource.adapterChipId,
          isStnAdapter: _realDataSource.isStnAdapter,
          activeStnP3Ms: _realDataSource.activeStnP3Ms,
          renaultNativeActive: _realDataSource.isRenaultNativeActive,
          renaultActiveBlockId: _realDataSource.activeRenaultBlockId,
          statusText: activeBaud != null
              ? AppL10n.pickSystem(
                  '$resolvedName conectado ($activeBaud bps • KWP2000)',
                  '$resolvedName connected ($activeBaud bps • KWP2000)',
                )
              : AppL10n.pickSystem(
                  '$resolvedName conectado (KWP2000)',
                  '$resolvedName connected (KWP2000)',
                ),
        );
      } else if (liveStatus == ObdLinkStatus.adapterConnectedEcuWaiting) {
        state = state.copyWith(
          linkStatus: liveStatus,
          isConnecting: false,
          isConnected: false,
          reconnectAttempt: 0,
          activeUsbBaudRate: activeBaud,
          adapterChipId: _realDataSource.adapterChipId,
          isStnAdapter: _realDataSource.isStnAdapter,
          activeStnP3Ms: _realDataSource.activeStnP3Ms,
          renaultNativeActive: _realDataSource.isRenaultNativeActive,
          renaultActiveBlockId: _realDataSource.activeRenaultBlockId,
          statusText: AppL10n.pickSystem(
            '$resolvedName listo • Esperando contacto del vehículo (ECU)...',
            '$resolvedName ready • Waiting for vehicle ignition (ECU)...',
          ),
        );
      }
    } catch (e) {
      if (_disposed || attemptId != _connectAttemptId) return;
      if (e is PlatformException &&
          (e.code == 'USB_PERM_DENIED' || e.code == 'NO_USB_DEVICE')) {
        if (e.code == 'USB_PERM_DENIED') {
          _usbPermissionDeniedUntilManual = true;
          _stopUsbPresenceWatcher();
        }
        state = state.copyWith(
          linkStatus: ObdLinkStatus.disconnected,
          isConnecting: false,
          isConnected: false,
          reconnectAttempt: 0,
          clearActiveUsbBaud: true,
          statusText: e.code == 'USB_PERM_DENIED'
              ? AppL10n.pickSystem(
                  'Permiso USB denegado. Toca Reconectar para autorizar.',
                  'USB permission denied. Tap Reconnect to allow access.',
                )
              : AppL10n.pickSystem(
                  'No se detectó adaptador USB OBD2 conectado.',
                  'No USB OBD2 adapter detected.',
                ),
        );
        if (e.code == 'NO_USB_DEVICE') {
          _syncUsbPresenceWatcher();
        }
        return;
      }
      state = state.copyWith(
        linkStatus: ObdLinkStatus.reconnecting,
        isConnecting: false,
        isConnected: false,
        clearActiveUsbBaud: true,
      );
      _scheduleAutoReconnect();
    }
  }

  Future<void> connectToBluetoothAdapter({
    required String macAddress,
    required String deviceName,
    bool isAutoRetry = false,
  }) async {
    _hasUserConfigMutation = true;
    final attemptId = ++_connectAttemptId;
    _cancelAutoReconnect();
    _stopUsbPresenceWatcher();
    if (!isAutoRetry) {
      _usbPermissionDeniedUntilManual = false;
    }

    state = state.copyWith(
      ecuEnabled: true,
      transportType: ObdTransportType.bluetooth,
      mode: ObdConnectionMode.realElm327Bluetooth,
      linkStatus: ObdLinkStatus.connecting,
      selectedMacAddress: macAddress,
      selectedDeviceName: deviceName,
      clearActiveUsbBaud: true,
      clearDiagnostics: true,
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
      await prefs.setString(_savedTransportKey, ObdTransportType.bluetooth.id);
      await prefs.setString(_savedMacKey, macAddress);
      await prefs.setString(_savedNameKey, deviceName);
    } catch (_) {}

    await _simulatorDataSource.disconnect();
    if (_realDataSource.currentLinkStatus != ObdLinkStatus.disconnected ||
        _realDataSource.activeTransport != ObdTransportType.bluetooth) {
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
          adapterChipId: _realDataSource.adapterChipId,
          isStnAdapter: _realDataSource.isStnAdapter,
          activeStnP3Ms: _realDataSource.activeStnP3Ms,
          renaultNativeActive: _realDataSource.isRenaultNativeActive,
          renaultActiveBlockId: _realDataSource.activeRenaultBlockId,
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
          adapterChipId: _realDataSource.adapterChipId,
          isStnAdapter: _realDataSource.isStnAdapter,
          activeStnP3Ms: _realDataSource.activeStnP3Ms,
          renaultNativeActive: _realDataSource.isRenaultNativeActive,
          renaultActiveBlockId: _realDataSource.activeRenaultBlockId,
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
    _hasUserConfigMutation = true;
    _connectAttemptId++;
    _cancelAutoReconnect();
    if (nextMode == ObdConnectionMode.trackSimulator) {
      _stopUsbPresenceWatcher();
      await _realDataSource.disconnect();
      await _simulatorDataSource.connect();
      state = state.copyWith(
        ecuEnabled: true,
        mode: ObdConnectionMode.trackSimulator,
        linkStatus: ObdLinkStatus.connectedEcuReady,
        isConnecting: false,
        isConnected: true,
        reconnectAttempt: 0,
        clearActiveUsbBaud: true,
        clearDiagnostics: true,
        statusText: AppL10n.pickSystem(
          'Simulador F4R Activo',
          'F4R Simulator Active',
        ),
      );
    } else {
      await _simulatorDataSource.disconnect();
      final targetTransport = nextMode == ObdConnectionMode.realElm327Usb
          ? ObdTransportType.usb
          : ObdTransportType.bluetooth;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_savedTransportKey, targetTransport.id);
      } catch (_) {}
      state = state.copyWith(
        transportType: targetTransport,
        mode: nextMode,
        linkStatus: _realDataSource.currentLinkStatus,
        isConnecting: false,
        isConnected: _realDataSource.isConnected,
        reconnectAttempt: 0,
        statusText: targetTransport == ObdTransportType.usb
            ? AppL10n.pickSystem(
                'Listo para conectar por USB Serial',
                'Ready to connect over USB Serial',
              )
            : (state.selectedDeviceName != null
                ? AppL10n.pickSystem(
                    'Listo para conectar a ${state.selectedDeviceName}',
                    'Ready to connect to ${state.selectedDeviceName}',
                  )
                : AppL10n.pickSystem(
                    'Selecciona tu adaptador OBD2 en la pestaña ECU',
                    'Select your OBD2 adapter in the ECU tab',
                  )),
      );
      if (state.ecuEnabled) {
        if (targetTransport == ObdTransportType.usb) {
          await scanUsbDevices();
          if (state.usbDevices.isNotEmpty) {
            final chosen = state.selectedUsbDeviceId != null
                ? (state.usbDevices
                        .where((d) => d.deviceId == state.selectedUsbDeviceId)
                        .firstOrNull ??
                    state.usbDevices.first)
                : state.usbDevices.first;
            await connectToUsbAdapter(
              deviceId: chosen.deviceId,
              deviceName: chosen.displayName,
              baudRate: state.preferredUsbBaudRate,
            );
          }
        } else if (state.selectedMacAddress != null) {
          await connectToBluetoothAdapter(
            macAddress: state.selectedMacAddress!,
            deviceName: state.selectedDeviceName ?? 'ELM327',
          );
        }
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

  if (mode.isRealAdapter &&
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

  /// Procesa muestras de velocidad según la fuente global ([SpeedSourceMode]) para medir 0-100 km/h.
  void ingestSpeedSample(
    double speedKmh, {
    DateTime? now,
    bool isObd = false,
    bool isSimulator = false,
    SpeedSourceMode? speedSourceOverride,
  }) {
    final ts = now ?? DateTime.now();
    final mode =
        speedSourceOverride ?? ref.read(appSettingsProvider).speedSourceMode;
    if (!isSimulator && mode == SpeedSourceMode.gps) {
      if (isObd) return;
    } else if (isObd) {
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
    final mode = ref.read(appSettingsProvider).speedSourceMode;
    final obdReady = ref.read(obdConnectionModeProvider).linkStatus ==
        ObdLinkStatus.connectedEcuReady;
    if (mode != SpeedSourceMode.gps && obdReady) {
      return;
    }
    if (speedKmh > state.maxSpeedKmh) {
      state = state.copyWith(maxSpeedKmh: speedKmh);
    }
  }

  void recordFrame(ObdTelemetryFrame frame) {
    final mode = ref.read(appSettingsProvider).speedSourceMode;
    final useObdSpeed = frame.isSimulator || mode == SpeedSourceMode.obd;

    ref.read(zeroToHundredSprintProvider.notifier).ingestSpeedSample(
          frame.speedKmh.toDouble(),
          now: frame.timestamp,
          isObd: true,
          isSimulator: frame.isSimulator,
          speedSourceOverride: mode,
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
      maxSpeedKmh: useObdSpeed && frame.speedKmh > state.maxSpeedKmh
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
