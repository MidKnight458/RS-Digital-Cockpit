import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import '../models/obd_telemetry_frame.dart';
import 'renault_kwp_native.dart';

export 'renault_kwp_native.dart';

/// Perfil dinámico de sondeo K-Line (10.4 kbps):
/// - Sobre **Bluetooth**, optimiza el ancho de banda compartido con audio A2DP (`backgroundMinimal` en pestañas secundarias).
/// - Sobre **USB Serial**, mantiene sondeo continuo (`rsMonitorFast`) en todas las pestañas sin pausar la telemetría.
/// - `rpmOnly`: prioriza RPM (`010C1`) en el tacómetro (en USB refresca velocidad y refrigerante más rápido).
/// - `engineParameters`: 0% RPM; dedica el bus únicamente a los mini-gauges del motor F4R.
/// - `rsMonitorFast`: alterna RPM rápido (`010C1`) con velocidad, TPS, refrigerante y slots extra.
/// - `backgroundMinimal`: carga mínima para coexistencia Bluetooth A2DP en pestañas secundarias (solo `010D` lento).
enum ObdPollingProfile {
  rpmOnly,
  engineParameters,
  rsMonitorFast,
  backgroundMinimal,
}

/// Transporte físico hacia el adaptador ELM327 / STN / vLinker.
enum ObdTransportType {
  bluetooth('bluetooth'),
  usb('usb'),
  wifi('wifi');

  final String id;
  const ObdTransportType(this.id);

  static ObdTransportType fromId(String? raw) {
    return ObdTransportType.values.firstWhere(
      (t) => t.id == raw,
      orElse: () => ObdTransportType.bluetooth,
    );
  }
}

/// Estado real del enlace OBD-II (Bluetooth RFCOMM / USB Serial) + ECU Siemens Sirius 34
enum ObdLinkStatus {
  disconnected,
  connecting,
  adapterConnectedEcuWaiting,
  connectedEcuReady,
  reconnecting,
}

/// Contrato Polimórfico de Origen de Datos OBD-II (ECU Siemens Sirius 34 - KWP2000).
abstract class ObdDataSource {
  Stream<ObdTelemetryFrame> get telemetryStream;
  Stream<List<String>> get rawTerminalLogStream;
  Stream<ObdLinkStatus> get linkStatusStream;
  ObdTelemetryFrame get currentFrame;
  List<String> get currentLogs;
  ObdLinkStatus get currentLinkStatus;
  bool get isConnected;
  String get sourceName;

  void setPollingProfile(
    ObdPollingProfile profile, {
    bool includeExtendedPids = false,
    Set<String> extraPriorityPids = const <String>{},
  });

  Future<void> connect({String? macAddress});
  Future<void> disconnect();
  Future<List<Sirius34DtcFault>> readSirius34DtcCodes();
  Future<void> clearSirius34DtcCodes();
  Future<RenaultNativeScanResult> scanRenaultNativeBlocks();
}

/// Parser determinista de respuestas hexadecimales OBD-II (Modo 01 y Modo 03)
/// Compatible con respuestas con o sin espacios (`ATS0` / `ATS1`) y encabezados KWP2000.
class Sirius34KwpParser {
  const Sirius34KwpParser._();

  /// PID 010C: Engine RPM -> ((A * 256) + B) / 4
  static double? parseRpm(String rawHex) {
    final bytes = _extractMode01Payload(rawHex, '410C', expectedBytes: 2);
    if (bytes == null) return null;
    return ((bytes[0] * 256) + bytes[1]) / 4.0;
  }

  /// PID 010D: Vehicle Speed -> A (km/h)
  static int? parseSpeedKmh(String rawHex) {
    final bytes = _extractMode01Payload(rawHex, '410D', expectedBytes: 1);
    if (bytes == null) return null;
    return bytes[0];
  }

  /// PID 01A6: Odómetro total ECU (OBD-II SAE J1979) -> ((A<<24)|(B<<16)|(C<<8)|D) / 10.0 km
  static double? parseOdometerKm(String rawHex) {
    final bytes = _extractMode01Payload(rawHex, '41A6', expectedBytes: 4);
    if (bytes == null) return null;
    final rawTenths = (bytes[0] * 16777216) +
        (bytes[1] * 65536) +
        (bytes[2] * 256) +
        bytes[3];
    if (rawTenths < 0) return null;
    return rawTenths / 10.0;
  }

  /// PID 0131: Distancia recorrida desde borrado de DTCs -> (A * 256) + B km
  static int? parseDistanceSinceCodesClearedKm(String rawHex) {
    final bytes = _extractMode01Payload(rawHex, '4131', expectedBytes: 2);
    if (bytes == null) return null;
    return (bytes[0] * 256) + bytes[1];
  }

  /// Estima marcha (1..5) usando relaciones JC5-129 / F4R (km/h por cada 1000 RPM).
  /// Devuelve `0` si el deslizamiento supera `maxRelativeError` o la velocidad es
  /// físicamente incompatible con la marcha estimada.
  static int estimateGearJc5129(
    double rpm,
    int speedKmh, {
    double maxRelativeError = 0.16,
  }) {
    if (speedKmh <= 2 || rpm < 850) return 0;
    final kmhPer1k = speedKmh / (rpm / 1000.0);
    const ratios = <double>[8.3, 13.7, 19.3, 24.8, 31.8];
    var bestGear = 1;
    var bestDiff = (kmhPer1k - ratios[0]).abs();
    for (var i = 1; i < ratios.length; i++) {
      final diff = (kmhPer1k - ratios[i]).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestGear = i + 1;
      }
    }
    if (bestGear == 3 && speedKmh < 16) return 0;
    if (bestGear == 4 && speedKmh < 22) return 0;
    if (bestGear == 5 && speedKmh < 30) return 0;
    final relError = bestDiff / ratios[bestGear - 1];
    if (relError > maxRelativeError) return 0;
    return bestGear;
  }

  /// PID 0111: Throttle Position Sensor (TPS) -> (A * 100) / 255
  static double? parseThrottleTps(String rawHex) {
    final bytes = _extractMode01Payload(rawHex, '4111', expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] * 100.0) / 255.0;
  }

  /// PID 0104: Calculated Engine Load -> (A * 100) / 255
  static double? parseEngineLoad(String rawHex) {
    final bytes = _extractMode01Payload(rawHex, '4104', expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] * 100.0) / 255.0;
  }

  /// PID 010E: Ignition Timing Advance -> (A / 2) - 64
  static double? parseTimingAdvance(String rawHex) {
    final bytes = _extractMode01Payload(rawHex, '410E', expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] / 2.0) - 64.0;
  }

  /// PID 010B: Intake Manifold Absolute Pressure (MAP) -> A (kPa)
  static int? parseMapKpa(String rawHex) {
    final bytes = _extractMode01Payload(rawHex, '410B', expectedBytes: 1);
    if (bytes == null) return null;
    return bytes[0];
  }

  /// PID 0105 / 010F: Temperature -> A - 40 (°C)
  static double? parseTemperatureC(String rawHex, String headerPrefix) {
    final bytes = _extractMode01Payload(rawHex, headerPrefix, expectedBytes: 1);
    if (bytes == null) return null;
    return (bytes[0] - 40).toDouble();
  }

  /// Voltaje por comando ATRV (ej. "14.2V" o "ATRV 12.6V") o PID 0142 (((A*256)+B)/1000)
  static double? parseVoltage(String rawResponse) {
    final upper = rawResponse.toUpperCase();
    final match = RegExp(r'(\d{1,2}\.\d{1,2})\s*V?').firstMatch(upper);
    if (match != null) {
      final directVal = double.tryParse(match.group(1)!);
      if (directVal != null && directVal > 5.0 && directVal < 20.0) {
        return directVal;
      }
    }
    final bytes = _extractMode01Payload(upper, '4142', expectedBytes: 2);
    if (bytes != null) {
      return ((bytes[0] * 256) + bytes[1]) / 1000.0;
    }
    return null;
  }

  /// Decodifica respuestas reales del Modo 03 (`43 ...`) de la ECU.
  /// Si la ECU responde `43 00`, `NO DATA` o todos los bytes en `00`, devuelve lista vacía `[]`.
  static List<Sirius34DtcFault> parseMode03Dtcs(String rawHex) {
    final cleanedHex = _stripElmStatusWords(rawHex);
    if (cleanedHex.isEmpty) return const <Sirius34DtcFault>[];

    final idx = cleanedHex.indexOf('43');
    if (idx == -1) return const <Sirius34DtcFault>[];

    var payload = cleanedHex.substring(idx + 2);
    if (payload.isEmpty || RegExp(r'^0+$').hasMatch(payload)) {
      return const <Sirius34DtcFault>[];
    }

    final byteCount = payload.length ~/ 2;
    if (byteCount.isOdd && payload.length >= 6) {
      payload = payload.substring(2);
    }

    final faults = <Sirius34DtcFault>[];
    final seenCodes = <String>{};

    for (var i = 0; i + 4 <= payload.length; i += 4) {
      final byteA = int.tryParse(payload.substring(i, i + 2), radix: 16);
      final byteB = int.tryParse(payload.substring(i + 2, i + 4), radix: 16);
      if (byteA == null || byteB == null) continue;
      if (byteA == 0 && byteB == 0) continue;

      const prefixes = <String>['P', 'C', 'B', 'U'];
      final prefix = prefixes[(byteA >> 6) & 0x03];
      final d1 = ((byteA >> 4) & 0x03).toString();
      final d2 = (byteA & 0x0F).toRadixString(16).toUpperCase();
      final d3 = ((byteB >> 4) & 0x0F).toRadixString(16).toUpperCase();
      final d4 = (byteB & 0x0F).toRadixString(16).toUpperCase();
      final code = '$prefix$d1$d2$d3$d4';

      if (seenCodes.add(code)) {
        final info = _lookupSirius34DtcMetadata(code);
        faults.add(
          Sirius34DtcFault(
            code: code,
            renaultDfCode: info.$1,
            description: info.$2,
            subsystem: info.$3,
            detectedAt: DateTime.now(),
          ),
        );
      }
    }
    return faults;
  }

  static (String, String, String) _lookupSirius34DtcMetadata(String code) {
    return switch (code) {
      'P0010' => (
          'DF119 / Sirius 34',
          'Circuito actuador decalador de árbol de levas VVT',
          'Distribución Variable F4R'
        ),
      'P0105' || 'P0106' || 'P0107' || 'P0108' => (
          'DF079 / Sirius 34',
          'Circuito sensor de presión absoluta del colector (MAP)',
          'Admisión F4R'
        ),
      'P0110' || 'P0112' || 'P0113' => (
          'DF002 / Sirius 34',
          'Circuito sensor de temperatura de aire de admisión (IAT)',
          'Sensores Motor'
        ),
      'P0115' || 'P0117' || 'P0118' => (
          'DF001 / Sirius 34',
          'Circuito sensor de temperatura de refrigerante (ECT)',
          'Sistema Térmico'
        ),
      'P0120' || 'P0121' || 'P0122' || 'P0123' => (
          'DF053 / Sirius 34',
          'Circuito sensor de posición de mariposa motorizada (TPS)',
          'Cuerpo de Aceleración'
        ),
      'P0130' || 'P0135' => (
          'DF092 / Sirius 34',
          'Circuito sonda lambda anterior (Banco 1 Sensor 1)',
          'Control de Emisiones'
        ),
      'P0136' || 'P0141' => (
          'DF093 / Sirius 34',
          'Circuito sonda lambda posterior (Banco 1 Sensor 2)',
          'Control de Emisiones'
        ),
      'P0300' || 'P0301' || 'P0302' || 'P0303' || 'P0304' => (
          'DF059 / Sirius 34',
          'Fallo de encendido detectado en cilindros',
          'Encendido / Inyección'
        ),
      'P0313' => (
          'DF061 / Sirius 34',
          'Fallo de encendido detectado con bajo nivel de combustible',
          'Inyección Secuencial'
        ),
      'P0325' => (
          'DF065 / Sirius 34',
          'Circuito sensor de picado / detonación (Knock Sensor)',
          'Encendido Sirius 34'
        ),
      'P0335' => (
          'DF045 / Sirius 34',
          'Circuito sensor de posición del cigüeñal (PMS / CKP)',
          'Sincronización Motor'
        ),
      'P0500' => (
          'DF017 / Sirius 34',
          'Señal de velocidad del vehículo',
          'Transmisión / ABS'
        ),
      _ => (
          'OBD-II / Sirius 34',
          'Código de diagnóstico reportado por la ECU ($code)',
          'Diagnóstico Motor'
        ),
    };
  }

  static String _stripElmStatusWords(String rawHex) {
    var upper = rawHex.toUpperCase();
    const statusTokens = <String>[
      'UNABLE TO CONNECT',
      'BUS INIT: ...OK',
      'BUS INIT: OK',
      'BUS INIT: ERROR',
      'BUS INIT',
      'SEARCHING...',
      'SEARCHING',
      'TIMEOUT',
      'NO DATA',
      'NODATA',
      'STOPPED',
      'CAN ERROR',
      'BUFFER FULL',
      'ELM327',
      'ERROR',
      'OK',
    ];
    for (final token in statusTokens) {
      upper = upper.replaceAll(token, ' ');
    }
    return upper.replaceAll(RegExp(r'[^0-9A-F]'), '');
  }

  static List<int>? _extractMode01Payload(
    String rawHex,
    String expectedPrefix, {
    required int expectedBytes,
  }) {
    final clean = _stripElmStatusWords(rawHex);
    final idx = clean.lastIndexOf(expectedPrefix);
    if (idx == -1) return null;
    final payloadStart = idx + expectedPrefix.length;
    final requiredChars = expectedBytes * 2;
    if (clean.length < payloadStart + requiredChars) return null;

    final result = <int>[];
    for (var i = 0; i < expectedBytes; i++) {
      final hexPair = clean.substring(
        payloadStart + (i * 2),
        payloadStart + (i * 2) + 2,
      );
      final parsed = int.tryParse(hexPair, radix: 16);
      if (parsed == null) return null;
      result.add(parsed);
    }
    return result;
  }

  /// Estima la marcha engranada en la caja JC5-129 del Clio RS 172 a partir de relación RPM/kmh
  static int estimateJc5Gear(double rpm, int speedKmh) {
    if (speedKmh < 4 || rpm < 700) return 0;
    final ratio = rpm / speedKmh;
    if (ratio > 105) return 1;
    if (ratio > 64) return 2;
    if (ratio > 45) return 3;
    if (ratio > 35) return 4;
    return 5;
  }
}

/// Filtro de marcha con detección de embrague e histéresis temporal para caja JC5-129.
/// Evita saltos falsos hacia marchas superiores al pisar el embrague en reducciones.
class Jc5GearTracker {
  int _confirmedGear = 0;
  int _candidateGear = 0;
  DateTime? _candidateSince;
  int _candidateSamples = 0;
  double? _lastRpm;
  DateTime? _lastTs;
  bool _clutchDisengaged = false;
  DateTime? _clutchSince;

  int get confirmedGear => _confirmedGear;
  bool get isClutchDisengaged => _clutchDisengaged;

  void reset() {
    _confirmedGear = 0;
    _candidateGear = 0;
    _candidateSince = null;
    _candidateSamples = 0;
    _lastRpm = null;
    _lastTs = null;
    _clutchDisengaged = false;
    _clutchSince = null;
  }

  int update({
    required double rpm,
    required int speedKmh,
    required DateTime now,
    double? dRpmPerSec,
  }) {
    if (speedKmh <= 2 || rpm < 750) {
      reset();
      return 0;
    }

    final double rpmSlope;
    if (dRpmPerSec != null && dRpmPerSec.isFinite) {
      rpmSlope = dRpmPerSec;
    } else if (_lastRpm != null && _lastTs != null) {
      final dtSec = now.difference(_lastTs!).inMilliseconds / 1000.0;
      if (dtSec > 0.03 && dtSec <= 2.5) {
        rpmSlope = (rpm - _lastRpm!) / dtSec;
      } else {
        rpmSlope = 0.0;
      }
    } else {
      rpmSlope = 0.0;
    }
    _lastRpm = rpm;
    _lastTs = now;

    final rapidDrop = speedKmh >= 6 && rpmSlope <= -450.0;
    final idleRolling = speedKmh >= 15 && rpm < 1050.0;
    final revBlip = speedKmh >= 6 && rpmSlope >= 1100.0;
    if (rapidDrop || idleRolling || revBlip) {
      _clutchDisengaged = true;
      _clutchSince ??= now;
      _candidateGear = 0;
      _candidateSince = null;
      _candidateSamples = 0;
      if (idleRolling || now.difference(_clutchSince!).inMilliseconds >= 450) {
        _confirmedGear = 0;
      }
      return _confirmedGear;
    }

    final candidate = Sirius34KwpParser.estimateGearJc5129(
      rpm,
      speedKmh,
      maxRelativeError: _confirmedGear == 0 ? 0.13 : 0.12,
    );
    final looseConfirmed = _confirmedGear > 0
        ? Sirius34KwpParser.estimateGearJc5129(
            rpm,
            speedKmh,
            maxRelativeError: 0.16,
          )
        : 0;

    if (candidate == _confirmedGear && _confirmedGear > 0) {
      _clutchDisengaged = false;
      _clutchSince = null;
      _candidateGear = 0;
      _candidateSince = null;
      _candidateSamples = 0;
      return _confirmedGear;
    }

    if (looseConfirmed == _confirmedGear &&
        _confirmedGear > 0 &&
        candidate == 0) {
      return _confirmedGear;
    }

    if (candidate == 0) {
      _candidateGear = 0;
      _candidateSince = null;
      _candidateSamples = 0;
      return _clutchDisengaged ? 0 : _confirmedGear;
    }

    if (rpmSlope <= -320.0 || rpmSlope >= 950.0) {
      _candidateGear = 0;
      _candidateSince = null;
      _candidateSamples = 0;
      return _confirmedGear;
    }

    if (candidate != _candidateGear) {
      _candidateGear = candidate;
      _candidateSince = now;
      _candidateSamples = 1;
      return _confirmedGear;
    }

    _candidateSamples++;
    final minMs =
        (candidate > _confirmedGear && _confirmedGear > 0 && rpmSlope < -80.0)
            ? 550
            : 380;
    if (_candidateSamples >= 2 &&
        _candidateSince != null &&
        now.difference(_candidateSince!).inMilliseconds >= minMs) {
      _confirmedGear = candidate;
      _clutchDisengaged = false;
      _clutchSince = null;
      _candidateGear = 0;
      _candidateSince = null;
      _candidateSamples = 0;
    }
    return _confirmedGear;
  }
}

// =============================================================================
// 1. IMPLEMENTACIÓN REAL: BLUETOOTH RFCOMM / USB SERIAL -> ELM327 (KWP2000)
// =============================================================================

class RealElm327BluetoothDataSource implements ObdDataSource {
  static const MethodChannel _rfcommChannel =
      MethodChannel('com.renaultsport.clio172/rfcomm');
  static const MethodChannel _usbChannel =
      MethodChannel('com.renaultsport.clio172/obd_usb');

  final StreamController<ObdTelemetryFrame> _telemetryController =
      StreamController<ObdTelemetryFrame>.broadcast();
  final StreamController<List<String>> _logController =
      StreamController<List<String>>.broadcast();
  final StreamController<ObdLinkStatus> _linkStatusController =
      StreamController<ObdLinkStatus>.broadcast();

  final List<String> _terminalLogs = <String>[];
  ObdLinkStatus _linkStatus = ObdLinkStatus.disconnected;
  ObdPollingProfile _pollingProfile = ObdPollingProfile.rpmOnly;
  ObdTransportType _activeTransport = ObdTransportType.bluetooth;
  int? _activeUsbBaudRate;
  int? _requestedUsbBaudRate;
  String? _activeUsbDriverName;
  String? _adapterChipId;
  bool _isStnAdapter = false;
  int? _activeStnP3Ms;
  bool _usbTurboEnabled = true;
  bool _renaultNativeBlocksEnabled = false;
  RenaultKwpBlockProfile? _customRenaultProfile;
  RenaultKwpBlockProfile? _activeRenaultProfile;
  bool _usingRenaultPhysicalHeader = false;
  bool _scanInProgress = false;
  bool _includeExtendedPids = false;
  Set<String> _extraPriorityPids = const <String>{};
  final Jc5GearTracker _gearTracker = Jc5GearTracker();
  bool _pollingActive = false;
  bool _ecuReady = false;
  bool _turboConfigured = false;
  bool _supportsSingleFrameSuffix = false;
  int _sessionToken = 0;
  Future<void> _serialLock = Future<void>.value();
  ObdTelemetryFrame _currentFrame =
      ObdTelemetryFrame.initial(isSimulator: false);

  ObdTransportType get activeTransport => _activeTransport;
  int? get activeUsbBaudRate => _activeUsbBaudRate;
  String? get activeUsbDriverName => _activeUsbDriverName;
  String? get adapterChipId => _adapterChipId;
  bool get isStnAdapter => _isStnAdapter;
  int? get activeStnP3Ms => _activeStnP3Ms;
  bool get usbTurboEnabled => _usbTurboEnabled;
  bool get renaultNativeBlocksEnabled => _renaultNativeBlocksEnabled;
  bool get isRenaultNativeActive => _activeRenaultProfile != null;
  String? get activeRenaultBlockId => _activeRenaultProfile?.id;

  void setUsbTurboEnabled(bool enabled) {
    _usbTurboEnabled = enabled;
  }

  void setRenaultNativeBlocksEnabled(bool enabled) {
    _renaultNativeBlocksEnabled = enabled;
    if (!enabled) {
      _activeRenaultProfile = null;
      if (_usingRenaultPhysicalHeader && _ecuReady) {
        unawaited(_restoreObdStandardHeader());
      }
    } else if (_ecuReady && _activeRenaultProfile == null) {
      unawaited(_tryActivateRenaultNativeBlock());
    }
  }

  void setCustomRenaultProfile(RenaultKwpBlockProfile? profile) {
    _customRenaultProfile = profile;
  }

  MethodChannel get _activeChannel =>
      _activeTransport == ObdTransportType.usb ? _usbChannel : _rfcommChannel;

  static const List<String> kGenuineElm327InitSequence = <String>[
    'ATZ',
    'ATE0',
    'ATL0',
    'ATS0',
    'ATH0',
    'ATAT1',
  ];

  @override
  Stream<ObdTelemetryFrame> get telemetryStream => _telemetryController.stream;

  @override
  Stream<List<String>> get rawTerminalLogStream => _logController.stream;

  @override
  Stream<ObdLinkStatus> get linkStatusStream => _linkStatusController.stream;

  @override
  ObdTelemetryFrame get currentFrame => _currentFrame;

  @override
  List<String> get currentLogs => List<String>.unmodifiable(_terminalLogs);

  @override
  ObdLinkStatus get currentLinkStatus => _linkStatus;

  @override
  bool get isConnected => _linkStatus == ObdLinkStatus.connectedEcuReady;

  @override
  String get sourceName => _activeTransport == ObdTransportType.usb
      ? 'ELM327 USB Serial (${_activeUsbDriverName ?? 'USB'})'
      : 'ELM327 RFCOMM (KWP2000 / Sirius 34)';

  @override
  void setPollingProfile(
    ObdPollingProfile profile, {
    bool includeExtendedPids = false,
    Set<String> extraPriorityPids = const <String>{},
  }) {
    final normalizedExtra = Set<String>.unmodifiable(
      extraPriorityPids.map((e) => e.trim().toUpperCase()),
    );
    final changed = _pollingProfile != profile ||
        _includeExtendedPids != includeExtendedPids ||
        _extraPriorityPids.length != normalizedExtra.length ||
        !_extraPriorityPids.containsAll(normalizedExtra);
    _pollingProfile = profile;
    _includeExtendedPids = includeExtendedPids;
    _extraPriorityPids = normalizedExtra;
    if (changed && _pollingActive) {
      final modeLabel = switch (profile) {
        ObdPollingProfile.rpmOnly => '100% RPM (010C1)',
        ObdPollingProfile.engineParameters => includeExtendedPids
            ? 'PARÁMETROS F4R COMPLETOS (0% RPM)'
            : 'PARÁMETROS F4R BÁSICOS (0% RPM)',
        ObdPollingProfile.rsMonitorFast =>
          'R.S. MONITOR (RPM + VELOCIDAD + TPS + TEMP)',
        ObdPollingProfile.backgroundMinimal => 'MODO MÍNIMO EN SEGUNDO PLANO',
      };
      _appendLog(
        normalizedExtra.isEmpty
            ? 'Perfil K-Line cambiado -> $modeLabel'
            : 'Perfil K-Line cambiado -> $modeLabel (+${normalizedExtra.join(',')})',
      );
    }
  }

  void _setLinkStatus(ObdLinkStatus nextStatus) {
    if (_linkStatus == nextStatus) return;
    _linkStatus = nextStatus;
    if (!_linkStatusController.isClosed) {
      _linkStatusController.add(nextStatus);
    }
  }

  void _appendLog(String entry) {
    final stamp = DateTime.now().toIso8601String().substring(11, 19);
    _terminalLogs.insert(0, '[$stamp] $entry');
    if (_terminalLogs.length > 80) {
      _terminalLogs.removeLast();
    }
    if (!_logController.isClosed) {
      _logController.add(List<String>.unmodifiable(_terminalLogs));
    }
  }

  void _emitCurrentFrame() {
    if (!_telemetryController.isClosed) {
      _telemetryController.add(_currentFrame);
    }
  }

  bool _isTimeoutOrEmpty(String resp) {
    final upper = resp.trim().toUpperCase();
    return upper.isEmpty || upper == 'TIMEOUT';
  }

  bool _isValidElmHandshakeReply(String resp) {
    if (_isTimeoutOrEmpty(resp)) return false;
    final upper = resp.toUpperCase();
    return upper.contains('OK') ||
        upper.contains('ELM') ||
        upper.contains('STN') ||
        upper.contains('VLINK') ||
        upper.contains('MIC33') ||
        upper.contains('OBD') ||
        upper.contains('V1.') ||
        upper.contains('V2.');
  }

  void _resetSessionCapabilities() {
    _adapterChipId = null;
    _isStnAdapter = false;
    _activeStnP3Ms = null;
    _activeRenaultProfile = null;
    _usingRenaultPhysicalHeader = false;
    _scanInProgress = false;
    _gearTracker.reset();
  }

  @override
  Future<void> connect({String? macAddress}) async {
    final targetMac = macAddress ?? '00:1D:A5:68:98:8B';
    final previousTransport = _activeTransport;
    final token = ++_sessionToken;
    _pollingActive = false;
    _ecuReady = false;
    _turboConfigured = false;
    _supportsSingleFrameSuffix = false;
    _resetSessionCapabilities();
    if (previousTransport != ObdTransportType.bluetooth) {
      await _closeChannelSilently(_usbChannel);
    }
    _activeTransport = ObdTransportType.bluetooth;
    _activeUsbBaudRate = null;
    _requestedUsbBaudRate = null;
    _activeUsbDriverName = null;
    _setLinkStatus(ObdLinkStatus.connecting);
    _appendLog('Abriendo socket RFCOMM SPP -> $targetMac...');

    try {
      await _rfcommChannel.invokeMethod<bool>('connect', <String, dynamic>{
        'address': targetMac,
      }).timeout(const Duration(seconds: 36));

      if (token != _sessionToken) return;
      await _runElm327HandshakeAndStartPolling(token);
    } catch (e) {
      if (token != _sessionToken) return;
      _appendLog('Error al conectar con adaptador OBD2: $e');
      _pollingActive = false;
      _ecuReady = false;
      await _closeSocketSilently();
      _resetFrameToZero();
      _setLinkStatus(ObdLinkStatus.disconnected);
      rethrow;
    }
  }

  Future<void> connectUsb({
    int? deviceId,
    String? deviceLabel,
    int? baudRate,
  }) async {
    final previousTransport = _activeTransport;
    final token = ++_sessionToken;
    _pollingActive = false;
    _ecuReady = false;
    _turboConfigured = false;
    _supportsSingleFrameSuffix = false;
    _resetSessionCapabilities();
    if (previousTransport != ObdTransportType.usb) {
      await _closeChannelSilently(_rfcommChannel);
    }
    _activeTransport = ObdTransportType.usb;
    _activeUsbBaudRate = null;
    _requestedUsbBaudRate =
        (baudRate != null && baudRate > 0) ? baudRate : null;
    _activeUsbDriverName = null;
    _setLinkStatus(ObdLinkStatus.connecting);

    final label = (deviceLabel != null && deviceLabel.trim().isNotEmpty)
        ? deviceLabel.trim()
        : 'OBD2 USB';
    final baudLabel = baudRate != null ? '$baudRate bps' : 'AUTO baud';
    _appendLog('Abriendo puerto USB Serial -> $label ($baudLabel)...');

    try {
      final connInfo = await _usbChannel.invokeMethod<Map<dynamic, dynamic>>(
        'connect',
        <String, dynamic>{
          if (deviceId != null) 'deviceId': deviceId,
          if (baudRate != null && baudRate > 0) 'baudRate': baudRate,
        },
      ).timeout(const Duration(seconds: 32));

      if (token != _sessionToken) return;
      final resolvedBaud = (connInfo?['baudRate'] as num?)?.toInt();
      final resolvedDriver = connInfo?['driverName'] as String?;
      final rawProduct = (connInfo?['productName'] as String?)?.trim();
      final resolvedProduct =
          (rawProduct != null && rawProduct.isNotEmpty) ? rawProduct : label;
      _activeUsbBaudRate = resolvedBaud;
      _activeUsbDriverName = resolvedDriver;
      _appendLog(
        'Puerto USB Serial listo ($resolvedProduct · ${resolvedDriver ?? 'Serial'} @ ${resolvedBaud ?? 115200} bps)',
      );
      await _runElm327HandshakeAndStartPolling(token);
    } catch (e) {
      if (token != _sessionToken) return;
      _appendLog('Error al conectar con adaptador USB OBD2: $e');
      _pollingActive = false;
      _ecuReady = false;
      await _closeSocketSilently();
      _resetFrameToZero();
      _setLinkStatus(ObdLinkStatus.disconnected);
      rethrow;
    }
  }

  Future<void> _runElm327HandshakeAndStartPolling(int token) async {
    var validAtReplies = 0;
    for (final cmd in kGenuineElm327InitSequence) {
      if (token != _sessionToken) return;
      final isReset = cmd == 'ATZ';
      var resp = await _sendCommandSerialized(
        cmd,
        timeoutMs: isReset ? 2500 : 1000,
        expectedToken: token,
      );
      if (token != _sessionToken) return;
      _appendLog('TX: $cmd  =>  RX: $resp');
      if (isReset &&
          (_isTimeoutOrEmpty(resp) || !_isValidElmHandshakeReply(resp))) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (token != _sessionToken) return;
        final retryResp = await _sendCommandSerialized(
          cmd,
          timeoutMs: 2500,
          expectedToken: token,
        );
        if (token != _sessionToken) return;
        _appendLog('TX: ATZ (retry wake)  =>  RX: $retryResp');
        resp = retryResp;
      }
      if (_isValidElmHandshakeReply(resp)) {
        validAtReplies++;
      }
      if (isReset) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    }

    if (token != _sessionToken) return;

    if (validAtReplies == 0) {
      _appendLog(
        _activeTransport == ObdTransportType.usb
            ? 'Timeout en puerto USB Serial: el adaptador no respondió a ATZ/ATE0. Cerrando puerto.'
            : 'Timeout en puerto Bluetooth: el adaptador ELM327 no respondió a ATZ/ATE0. Cerrando socket.',
      );
      await _closeSocketSilently();
      _resetFrameToZero();
      _setLinkStatus(ObdLinkStatus.disconnected);
      throw StateError('Timeout en puerto OBD2: ELM327 sin respuesta.');
    }

    // Identificar chip STN / vLinker y negociar subida de baud rate solo DESPUÉS de ATZ.
    final stiRaw = await _sendCommandSerialized(
      'STI',
      timeoutMs: 600,
      expectedToken: token,
    );
    if (token != _sessionToken) return;
    _appendLog('TX: STI  =>  RX: $stiRaw');
    final stiUpper = stiRaw.toUpperCase();
    if (!_isTimeoutOrEmpty(stiRaw) && !stiUpper.contains('?')) {
      _adapterChipId = stiRaw.trim();
      _isStnAdapter = stiUpper.contains('STN') ||
          stiUpper.contains('VLINK') ||
          stiUpper.contains('MIC33') ||
          stiUpper.contains('OBDLINK');
    }

    if (_activeTransport == ObdTransportType.usb &&
        _usbTurboEnabled &&
        _isStnAdapter &&
        _requestedUsbBaudRate == null &&
        (_activeUsbBaudRate ?? 115200) < 500000) {
      try {
        final upgradeInfo =
            await _usbChannel.invokeMethod<Map<dynamic, dynamic>>(
          'upgradeStnBaudRate',
          const <String, dynamic>{'targetBaudRate': 500000},
        ).timeout(const Duration(seconds: 3));
        if (token != _sessionToken) return;
        if (upgradeInfo?['upgraded'] == true) {
          _activeUsbBaudRate =
              (upgradeInfo?['baudRate'] as num?)?.toInt() ?? 500000;
          _appendLog(
            'STN Turbo USB: baud rate elevado a $_activeUsbBaudRate bps',
          );
        }
      } catch (e) {
        _appendLog('STN Turbo USB: manteniendo $_activeUsbBaudRate bps ($e)');
      }
    }

    final rawVolts = await _sendCommandSerialized(
      'ATRV',
      timeoutMs: 1200,
      expectedToken: token,
    );
    if (token != _sessionToken) return;
    _appendLog('TX: ATRV  =>  RX: $rawVolts');
    final initialVolts = Sirius34KwpParser.parseVoltage(rawVolts);
    if (initialVolts != null) {
      _currentFrame = _currentFrame.copyWith(
        batteryVolts: initialVolts,
        timestamp: DateTime.now(),
      );
      _emitCurrentFrame();
    }

    var ecuResponding = false;

    await _sendCommandSerialized('ATSP5', timeoutMs: 800, expectedToken: token);
    if (token != _sessionToken) return;
    _appendLog('Iniciando K-Line Fast Init (ATSP5)...');
    final fastInitResp = await _sendCommandSerialized(
      '010C',
      timeoutMs: 4200,
      expectedToken: token,
    );
    if (token != _sessionToken) return;
    _appendLog('TX: 010C (ATSP5)  =>  RX: $fastInitResp');
    if (Sirius34KwpParser.parseRpm(fastInitResp) != null ||
        fastInitResp.contains('410C') ||
        fastInitResp.contains('41 0C')) {
      ecuResponding = true;
    }

    if (!ecuResponding && token == _sessionToken) {
      _appendLog('Probando KWP2000 5-Baud Init (ATSP4)...');
      await _sendCommandSerialized('ATSP4',
          timeoutMs: 800, expectedToken: token);
      if (token != _sessionToken) return;
      final slowInitResp = await _sendCommandSerialized(
        '010C',
        timeoutMs: 5200,
        expectedToken: token,
      );
      if (token != _sessionToken) return;
      _appendLog('TX: 010C (ATSP4)  =>  RX: $slowInitResp');
      if (Sirius34KwpParser.parseRpm(slowInitResp) != null ||
          slowInitResp.contains('410C') ||
          slowInitResp.contains('41 0C')) {
        ecuResponding = true;
      }
    }

    if (!ecuResponding && token == _sessionToken) {
      _appendLog('Activando búsqueda automática de protocolo (ATSP0)...');
      await _sendCommandSerialized('ATSP0',
          timeoutMs: 800, expectedToken: token);
      if (token != _sessionToken) return;
      final autoInitResp = await _sendCommandSerialized(
        '010C',
        timeoutMs: 6000,
        expectedToken: token,
      );
      if (token != _sessionToken) return;
      _appendLog('TX: 010C (ATSP0)  =>  RX: $autoInitResp');
      if (Sirius34KwpParser.parseRpm(autoInitResp) != null ||
          autoInitResp.contains('410C') ||
          autoInitResp.contains('41 0C')) {
        ecuResponding = true;
      }
    }

    if (token != _sessionToken) return;

    final activeProto = await _sendCommandSerialized(
      'ATDP',
      timeoutMs: 1000,
      expectedToken: token,
    );
    if (token != _sessionToken) return;
    _appendLog('Protocolo activo: $activeProto');

    _ecuReady = ecuResponding;
    if (ecuResponding) {
      await _configureTurboKLineAndSeedCoolant(token: token);
      if (token != _sessionToken) return;
      _setLinkStatus(ObdLinkStatus.connectedEcuReady);
    } else {
      await _sendCommandSerialized('ATSP5',
          timeoutMs: 800, expectedToken: token);
      if (token != _sessionToken) return;
      _appendLog(
        'Adaptador ELM327 listo, pero la ECU no responde aún. Esperando contacto (llave en ON)...',
      );
      _setLinkStatus(ObdLinkStatus.adapterConnectedEcuWaiting);
    }

    _currentFrame = _currentFrame.copyWith(
      activeProtocol: activeProto.isNotEmpty && activeProto != 'TIMEOUT'
          ? activeProto
          : 'ISO 14230-4 KWP2000',
      timestamp: DateTime.now(),
    );
    _emitCurrentFrame();

    _pollingActive = true;
    unawaited(_startAdaptivePollingLoop(token));
  }

  Future<void> _configureTurboKLineAndSeedCoolant({int? token}) async {
    if (_turboConfigured) return;
    await _sendCommandSerialized('ATST19',
        timeoutMs: 500, expectedToken: token);
    if (token != null && token != _sessionToken) return;
    await _sendCommandSerialized('ATAT2', timeoutMs: 500, expectedToken: token);
    if (token != null && token != _sessionToken) return;

    final singleFrameTest = await _sendCommandSerialized(
      '010C1',
      timeoutMs: 900,
      expectedToken: token,
    );
    if (token != null && token != _sessionToken) return;
    final testRpmVal = Sirius34KwpParser.parseRpm(singleFrameTest);
    if (testRpmVal != null && !singleFrameTest.contains('?')) {
      _supportsSingleFrameSuffix = true;
      _currentFrame = _currentFrame.copyWith(rpm: testRpmVal);
      _appendLog(
          'Modo Turbo K-Line activo (010C1 Single-Frame + ATST19 + ATAT2)');
    } else {
      _supportsSingleFrameSuffix = false;
      _appendLog('Modo K-Line rápido activo (ATST19 + ATAT2)');
    }

    final initTempRaw = await _sendCommandSerialized(
      _pidCmd('0105'),
      timeoutMs: 900,
      expectedToken: token,
    );
    if (token != null && token != _sessionToken) return;
    final initTemp = Sirius34KwpParser.parseTemperatureC(initTempRaw, '4105');
    if (initTemp != null) {
      _currentFrame = _currentFrame.copyWith(
        coolantTempC: initTemp,
        timestamp: DateTime.now(),
      );
      _emitCurrentFrame();
    }

    if (_usbTurboEnabled && _isStnAdapter) {
      await _calibrateStnP3Timing(token: token);
      if (token != null && token != _sessionToken) return;
    }

    if (_renaultNativeBlocksEnabled) {
      await _tryActivateRenaultNativeBlock(token: token);
      if (token != null && token != _sessionToken) return;
    }

    _turboConfigured = true;
  }

  Future<bool> _probeStnP3Timing(int ms, {int? token}) async {
    final resp = await _sendCommandSerialized(
      'STPTRQ $ms',
      timeoutMs: 500,
      expectedToken: token,
    );
    if (token != null && token != _sessionToken) return false;
    if (!resp.toUpperCase().contains('OK')) return false;

    for (var i = 0; i < 2; i++) {
      final rpmRaw = await _sendCommandSerialized(
        _pidCmd('010C'),
        timeoutMs: 900,
        expectedToken: token,
      );
      if (token != null && token != _sessionToken) return false;
      if (Sirius34KwpParser.parseRpm(rpmRaw) == null) {
        return false;
      }
    }
    return true;
  }

  Future<void> _calibrateStnP3Timing({int? token}) async {
    if (await _probeStnP3Timing(20, token: token)) {
      if (token != null && token != _sessionToken) return;
      if (await _probeStnP3Timing(12, token: token)) {
        _activeStnP3Ms = 12;
      } else {
        await _sendCommandSerialized(
          'STPTRQ 20',
          timeoutMs: 500,
          expectedToken: token,
        );
        _activeStnP3Ms = 20;
      }
    } else {
      if (token != null && token != _sessionToken) return;
      await _sendCommandSerialized(
        'STPTRQ 56',
        timeoutMs: 500,
        expectedToken: token,
      );
      _activeStnP3Ms = 56;
    }
    _appendLog('STN K-Line P3 calibrado -> ${_activeStnP3Ms}ms');
  }

  Future<void> _restoreObdStandardHeader({int? token}) async {
    if (!_usingRenaultPhysicalHeader) return;
    await _sendCommandSerialized(
      'ATSH ${RenaultKwpRegistry.obdFunctionalHeader}',
      timeoutMs: 600,
      expectedToken: token,
    );
    _usingRenaultPhysicalHeader = false;
  }

  Future<void> _tryActivateRenaultNativeBlock({int? token}) async {
    final candidates = <({RenaultKwpBlockProfile profile, bool isCustom})>[
      if (_customRenaultProfile != null)
        (profile: _customRenaultProfile!, isCustom: true),
      ...RenaultKwpRegistry.builtInProfiles
          .map((p) => (profile: p, isCustom: false)),
    ];

    final groundRpm = _currentFrame.rpm > 300 ? _currentFrame.rpm : null;
    final groundCoolant =
        _currentFrame.coolantTempC > -30 ? _currentFrame.coolantTempC : null;

    for (final candidate in candidates) {
      if (token != null && token != _sessionToken) return;
      final profile = candidate.profile;
      try {
        if (profile.headerHex != null && profile.headerHex!.isNotEmpty) {
          await _sendCommandSerialized(
            'ATSH ${profile.headerHex}',
            timeoutMs: 600,
            expectedToken: token,
          );
          _usingRenaultPhysicalHeader = true;
        } else if (_usingRenaultPhysicalHeader) {
          await _restoreObdStandardHeader(token: token);
        }

        if (profile.initCommand != null && profile.initCommand!.isNotEmpty) {
          await _sendCommandSerialized(
            profile.initCommand!,
            timeoutMs: 1200,
            expectedToken: token,
          );
        }

        final raw = await _sendCommandSerialized(
          '21${profile.normalizedLid}',
          timeoutMs: 1000,
          expectedToken: token,
        );
        if (token != null && token != _sessionToken) return;
        final sample = profile.parseResponse(raw);
        if (sample == null) continue;

        if (candidate.isCustom ||
            RenaultKwpRegistry.matchesObdGroundTruth(
              sample,
              obdRpm: groundRpm,
              obdCoolantC: groundCoolant,
            )) {
          _activeRenaultProfile = profile;
          _currentFrame = sample.applyToFrame(
            _currentFrame,
            kLineHz: _currentFrame.kLineHz,
          );
          _emitCurrentFrame();
          _appendLog(
            'Bloque nativo Renault activo: 21${profile.normalizedLid} (${profile.id})',
          );
          return;
        }
      } catch (_) {}
    }

    _activeRenaultProfile = null;
    await _restoreObdStandardHeader(token: token);
  }

  String _pidCmd(String basePid) =>
      _supportsSingleFrameSuffix ? '${basePid}1' : basePid;

  void _resetFrameToZero() {
    _currentFrame = ObdTelemetryFrame.initial(isSimulator: false);
    _emitCurrentFrame();
  }

  Future<void> _closeChannelSilently(MethodChannel channel) async {
    try {
      await channel
          .invokeMethod<bool>('disconnect')
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<void> _closeSocketSilently() => _closeChannelSilently(_activeChannel);

  Future<void> _startAdaptivePollingLoop(int token) async {
    var responsesInWindow = 0;
    var windowStart = DateTime.now();
    var lastCoolantRefreshInRpmMode = DateTime.now();
    var lastSpeedRefreshInRpmMode = DateTime.now();
    var lastOdometerRefresh = DateTime.fromMillisecondsSinceEpoch(0);
    var pidA6Supported = true;
    var pid31Supported = true;
    var pid0DSupportedInRs = true;
    var pid0DUnsupportedCount = 0;
    var pid11SupportedInRs = true;
    var pid11UnsupportedCount = 0;
    var pid0BSupportedInRs = true;
    var pid0BUnsupportedCount = 0;
    var pid0ESupportedInRs = true;
    var pid0EUnsupportedCount = 0;
    var pid0FSupportedInRs = true;
    var pid0FUnsupportedCount = 0;
    var paramSlotIndex = 0;
    var extraSlotIndex = 0;
    var secondaryTurn = 0;
    var cycleCount = 0;
    var consecutiveTimeouts = 0;
    var consecutiveIoErrors = 0;
    var nativeBlockFailures = 0;
    var waitProbeCycle = 0;
    var waitLineResetDone = false;

    Future<void> maybeRevertStnP3OnTimeout() async {
      if (consecutiveTimeouts == 2 &&
          _activeStnP3Ms != null &&
          _activeStnP3Ms! < 56) {
        await _sendCommandSerialized('STPTRQ 56', timeoutMs: 500);
        _activeStnP3Ms = 56;
        _appendLog(
          'STN P3 revertido automáticamente a 56ms (estándar KWP2000)',
        );
      }
    }

    while (_pollingActive && token == _sessionToken) {
      try {
        cycleCount++;

        if (_scanInProgress) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          continue;
        }

        if (!_ecuReady) {
          if (!waitLineResetDone) {
            if (_usingRenaultPhysicalHeader) {
              await _restoreObdStandardHeader(token: token);
              if (token != _sessionToken || !_pollingActive) break;
            }
            await _sendCommandSerialized(
              'ATST64',
              timeoutMs: 500,
              expectedToken: token,
            );
            if (token != _sessionToken || !_pollingActive) break;
            await _sendCommandSerialized(
              'ATAT1',
              timeoutMs: 500,
              expectedToken: token,
            );
            if (token != _sessionToken || !_pollingActive) break;
            if (_isStnAdapter &&
                _activeStnP3Ms != null &&
                _activeStnP3Ms! < 56) {
              await _sendCommandSerialized(
                'STPTRQ 56',
                timeoutMs: 500,
                expectedToken: token,
              );
              if (token != _sessionToken || !_pollingActive) break;
              _activeStnP3Ms = 56;
            }
            waitLineResetDone = true;
          }

          final slot = waitProbeCycle % 4;
          waitProbeCycle++;
          final String protoCmd;
          final int probeTimeoutMs;
          if (slot == 0 || slot == 1) {
            protoCmd = 'ATSP5';
            probeTimeoutMs = 4200;
          } else if (slot == 2) {
            protoCmd = 'ATSP4';
            probeTimeoutMs = 5200;
          } else {
            protoCmd = 'ATSP0';
            probeTimeoutMs = 6000;
          }

          await _sendCommandSerialized(
            'ATPC',
            timeoutMs: 500,
            expectedToken: token,
          );
          if (token != _sessionToken || !_pollingActive) break;
          await _sendCommandSerialized(
            protoCmd,
            timeoutMs: 800,
            expectedToken: token,
          );
          if (token != _sessionToken || !_pollingActive) break;
          final probe = await _sendCommandSerialized(
            '010C',
            timeoutMs: probeTimeoutMs,
            expectedToken: token,
          );
          if (token != _sessionToken || !_pollingActive) break;

          if (_isTimeoutOrEmpty(probe)) {
            consecutiveTimeouts++;
            if (consecutiveTimeouts >= 3) {
              await _handleLinkLost(
                token,
                'Sin respuesta del adaptador OBD2 (timeout). Iniciando reconexión...',
              );
              break;
            }
            await Future<void>.delayed(const Duration(milliseconds: 1200));
            continue;
          }

          consecutiveTimeouts = 0;
          consecutiveIoErrors = 0;
          final probeRpm = Sirius34KwpParser.parseRpm(probe);
          final hasValidRpmReply = probeRpm != null ||
              probe.contains('410C') ||
              probe.contains('41 0C');
          if (hasValidRpmReply) {
            _ecuReady = true;
            waitProbeCycle = 0;
            waitLineResetDone = false;
            final activeProto = await _sendCommandSerialized(
              'ATDP',
              timeoutMs: 800,
              expectedToken: token,
            );
            if (token != _sessionToken || !_pollingActive) break;
            await _configureTurboKLineAndSeedCoolant(token: token);
            if (token != _sessionToken || !_pollingActive) break;
            _currentFrame = _currentFrame.copyWith(
              rpm: probeRpm ?? _currentFrame.rpm,
              activeProtocol: activeProto.isNotEmpty && activeProto != 'TIMEOUT'
                  ? activeProto
                  : _currentFrame.activeProtocol,
              isSimulator: false,
              timestamp: DateTime.now(),
            );
            _emitCurrentFrame();
            _setLinkStatus(ObdLinkStatus.connectedEcuReady);
          } else {
            if (!probe.toUpperCase().contains('SEARCHING')) {
              final rawVoltsWait = await _sendCommandSerialized(
                'ATRV',
                timeoutMs: 900,
                expectedToken: token,
              );
              if (token != _sessionToken || !_pollingActive) break;
              if (_isTimeoutOrEmpty(rawVoltsWait)) {
                consecutiveTimeouts++;
                if (consecutiveTimeouts >= 3) {
                  await _handleLinkLost(
                    token,
                    'El adaptador ELM327 dejó de responder. Reconectando...',
                  );
                  break;
                }
              } else {
                final voltsWait = Sirius34KwpParser.parseVoltage(rawVoltsWait);
                if (voltsWait != null) {
                  _currentFrame = _currentFrame.copyWith(
                    batteryVolts: voltsWait,
                    rpm: 0.0,
                    speedKmh: 0,
                    timestamp: DateTime.now(),
                  );
                  _emitCurrentFrame();
                }
              }
            }
            await Future<void>.delayed(const Duration(milliseconds: 1500));
          }
          continue;
        }

        final activeProfile = _pollingProfile;

        if (_renaultNativeBlocksEnabled &&
            _activeRenaultProfile != null &&
            (activeProfile == ObdPollingProfile.engineParameters ||
                activeProfile == ObdPollingProfile.rsMonitorFast)) {
          final profile = _activeRenaultProfile!;
          if (profile.headerHex != null &&
              profile.headerHex!.isNotEmpty &&
              !_usingRenaultPhysicalHeader) {
            await _sendCommandSerialized('ATSH ${profile.headerHex}',
                timeoutMs: 600);
            _usingRenaultPhysicalHeader = true;
          }
          final rawBlock = await _sendCommandSerialized(
            '21${profile.normalizedLid}',
            timeoutMs: 1000,
          );
          if (token != _sessionToken || !_pollingActive) break;

          if (_isTimeoutOrEmpty(rawBlock)) {
            consecutiveTimeouts++;
            nativeBlockFailures++;
            await maybeRevertStnP3OnTimeout();
            if (consecutiveTimeouts >= 4) {
              await _handleLinkLost(
                token,
                'Timeout consecutivo en bloque nativo Renault 21${profile.normalizedLid}. Reconectando...',
              );
              break;
            }
          } else {
            consecutiveTimeouts = 0;
            consecutiveIoErrors = 0;
            final sample = profile.parseResponse(rawBlock);
            if (sample != null) {
              nativeBlockFailures = 0;
              responsesInWindow++;
              final kLineHz = _updateKLineHz(
                responsesInWindow: responsesInWindow,
                windowStart: windowStart,
                onReset: () {
                  responsesInWindow = 0;
                  windowStart = DateTime.now();
                },
              );
              _currentFrame = sample.applyToFrame(
                _currentFrame,
                kLineHz: kLineHz,
              );
              _emitCurrentFrame();
              if (cycleCount % 12 == 0) {
                _appendLog(
                  'KWP 21${profile.normalizedLid} (${kLineHz}Hz) -> ${_currentFrame.rpm.round()} RPM | ${_currentFrame.coolantTempC.toStringAsFixed(0)}°C | TPS:${_currentFrame.throttleTps.toStringAsFixed(0)}%',
                );
              }
            } else {
              nativeBlockFailures++;
            }
          }

          if (nativeBlockFailures >= 3) {
            nativeBlockFailures = 0;
            _activeRenaultProfile = null;
            await _restoreObdStandardHeader();
            _appendLog(
              'Bloque Renault 21${profile.normalizedLid} inestable; volviendo a OBD-II Modo 01.',
            );
          }
        } else if (activeProfile == ObdPollingProfile.rpmOnly) {
          if (_usingRenaultPhysicalHeader) {
            await _restoreObdStandardHeader();
          }
          final rawRpm = await _sendCommandSerialized(
            _pidCmd('010C'),
            timeoutMs: 900,
          );
          if (token != _sessionToken || !_pollingActive) break;

          if (_isTimeoutOrEmpty(rawRpm)) {
            consecutiveTimeouts++;
            await maybeRevertStnP3OnTimeout();
            if (consecutiveTimeouts >= 4) {
              await _handleLinkLost(
                token,
                'Timeout consecutivo en Línea K (adaptador desconectado). Reconectando...',
              );
              break;
            }
            continue;
          }

          consecutiveTimeouts = 0;
          consecutiveIoErrors = 0;

          if (_isEcuUnavailableReply(rawRpm)) {
            waitProbeCycle = 0;
            waitLineResetDone = false;
            await _enterEcuWaitingState(
              'ECU sin respuesta (llave apagada / $rawRpm). En espera...',
              token: token,
            );
            await Future<void>.delayed(const Duration(milliseconds: 1200));
            continue;
          }

          responsesInWindow++;
          final parsedRpm = Sirius34KwpParser.parseRpm(rawRpm);
          final kLineHz = _updateKLineHz(
            responsesInWindow: responsesInWindow,
            windowStart: windowStart,
            onReset: () {
              responsesInWindow = 0;
              windowStart = DateTime.now();
            },
          );

          if (parsedRpm != null) {
            final vvtOn = _currentFrame.coolantTempC >= 75.0 &&
                parsedRpm >= 5150.0 &&
                parsedRpm <= 7100.0;
            _currentFrame = _currentFrame.copyWith(
              rpm: parsedRpm,
              vvtDephaserActive: vvtOn,
              kLineHz: kLineHz,
              isSimulator: false,
              timestamp: DateTime.now(),
            );
            _emitCurrentFrame();
          }

          final coolantIntervalSec =
              _activeTransport == ObdTransportType.usb ? 12 : 25;
          if (DateTime.now()
                  .difference(lastCoolantRefreshInRpmMode)
                  .inSeconds >=
              coolantIntervalSec) {
            lastCoolantRefreshInRpmMode = DateTime.now();
            final rawTemp = await _sendCommandSerialized(
              _pidCmd('0105'),
              timeoutMs: 900,
            );
            final tempC = Sirius34KwpParser.parseTemperatureC(rawTemp, '4105');
            if (tempC != null) {
              _currentFrame = _currentFrame.copyWith(
                coolantTempC: tempC,
                timestamp: DateTime.now(),
              );
              _emitCurrentFrame();
            }
          }

          final speedIntervalMs =
              _activeTransport == ObdTransportType.usb ? 1000 : 2500;
          if (DateTime.now()
                  .difference(lastSpeedRefreshInRpmMode)
                  .inMilliseconds >=
              speedIntervalMs) {
            lastSpeedRefreshInRpmMode = DateTime.now();
            final rawSpd = await _sendCommandSerialized(
              _pidCmd('010D'),
              timeoutMs: 900,
            );
            final spd = Sirius34KwpParser.parseSpeedKmh(rawSpd);
            if (spd != null) {
              final nowTs = DateTime.now();
              _currentFrame = _currentFrame.copyWith(
                speedKmh: spd,
                estimatedGear: _gearTracker.update(
                  rpm: _currentFrame.rpm,
                  speedKmh: spd,
                  now: nowTs,
                ),
                timestamp: nowTs,
              );
              _emitCurrentFrame();
            }
          }

          if (cycleCount % 5 == 0 && _extraPriorityPids.isNotEmpty) {
            final rpmExtras = _extraPriorityPids
                .where((p) => p != '010C')
                .toList(growable: false);
            if (rpmExtras.isNotEmpty) {
              final extraCmd = rpmExtras[extraSlotIndex % rpmExtras.length];
              extraSlotIndex++;
              final isAt = extraCmd.startsWith('AT');
              final rawExtra = await _sendCommandSerialized(
                isAt ? extraCmd : _pidCmd(extraCmd),
                timeoutMs: 900,
              );
              if (token != _sessionToken || !_pollingActive) break;
              if (!_isTimeoutOrEmpty(rawExtra) &&
                  (isAt || !_isEcuUnavailableReply(rawExtra))) {
                final nowTs = DateTime.now();
                final parsedSpeed = extraCmd == '010D'
                    ? Sirius34KwpParser.parseSpeedKmh(rawExtra)
                    : null;
                _currentFrame = _currentFrame.copyWith(
                  speedKmh: parsedSpeed ?? _currentFrame.speedKmh,
                  estimatedGear: parsedSpeed != null
                      ? _gearTracker.update(
                          rpm: _currentFrame.rpm,
                          speedKmh: parsedSpeed,
                          now: nowTs,
                        )
                      : _currentFrame.estimatedGear,
                  throttleTps: extraCmd == '0111'
                      ? (Sirius34KwpParser.parseThrottleTps(rawExtra) ??
                          _currentFrame.throttleTps)
                      : _currentFrame.throttleTps,
                  coolantTempC: extraCmd == '0105'
                      ? (Sirius34KwpParser.parseTemperatureC(
                              rawExtra, '4105') ??
                          _currentFrame.coolantTempC)
                      : _currentFrame.coolantTempC,
                  intakeMapKpa: extraCmd == '010B'
                      ? (Sirius34KwpParser.parseMapKpa(rawExtra) ??
                          _currentFrame.intakeMapKpa)
                      : _currentFrame.intakeMapKpa,
                  engineLoad: extraCmd == '0104'
                      ? (Sirius34KwpParser.parseEngineLoad(rawExtra) ??
                          _currentFrame.engineLoad)
                      : _currentFrame.engineLoad,
                  timingAdvance: extraCmd == '010E'
                      ? (Sirius34KwpParser.parseTimingAdvance(rawExtra) ??
                          _currentFrame.timingAdvance)
                      : _currentFrame.timingAdvance,
                  intakeAirTempC: extraCmd == '010F'
                      ? (Sirius34KwpParser.parseTemperatureC(
                              rawExtra, '410F') ??
                          _currentFrame.intakeAirTempC)
                      : _currentFrame.intakeAirTempC,
                  batteryVolts: extraCmd == 'ATRV'
                      ? (Sirius34KwpParser.parseVoltage(rawExtra) ??
                          _currentFrame.batteryVolts)
                      : _currentFrame.batteryVolts,
                  timestamp: nowTs,
                );
                _emitCurrentFrame();
              }
            }
          }

          if (cycleCount % 16 == 0) {
            _appendLog(
              'K-Line RPM (${kLineHz}Hz) -> ${_currentFrame.rpm.round()} RPM | ${_currentFrame.coolantTempC.toStringAsFixed(0)}°C | ${_currentFrame.speedKmh}km/h',
            );
          }
        } else if (activeProfile == ObdPollingProfile.engineParameters) {
          final schedule = _includeExtendedPids
              ? const <String>[
                  '0105',
                  '0111',
                  '010D',
                  '010B',
                  '010E',
                  '0104',
                  '010F',
                  'ATRV',
                ]
              : const <String>[
                  '0105',
                  '0111',
                  '010D',
                  '010F',
                  'ATRV',
                ];

          final nextCmd = schedule[paramSlotIndex % schedule.length];
          paramSlotIndex++;

          final isAt = nextCmd.startsWith('AT');
          final rawResp = await _sendCommandSerialized(
            isAt ? nextCmd : _pidCmd(nextCmd),
            timeoutMs: 900,
          );
          if (token != _sessionToken || !_pollingActive) break;

          if (_isTimeoutOrEmpty(rawResp)) {
            consecutiveTimeouts++;
            await maybeRevertStnP3OnTimeout();
            if (consecutiveTimeouts >= 4) {
              await _handleLinkLost(
                token,
                'Timeout consecutivo leyendo sensores F4R. Reconectando...',
              );
              break;
            }
            continue;
          }

          consecutiveTimeouts = 0;
          consecutiveIoErrors = 0;

          if (!isAt && _isEcuUnavailableReply(rawResp)) {
            waitProbeCycle = 0;
            waitLineResetDone = false;
            await _enterEcuWaitingState(
              'ECU sin respuesta ($rawResp). En espera...',
              token: token,
            );
            await Future<void>.delayed(const Duration(milliseconds: 1200));
            continue;
          }

          responsesInWindow++;
          final kLineHz = _updateKLineHz(
            responsesInWindow: responsesInWindow,
            windowStart: windowStart,
            onReset: () {
              responsesInWindow = 0;
              windowStart = DateTime.now();
            },
          );

          var speed = _currentFrame.speedKmh;
          var gear = _currentFrame.estimatedGear;
          var tps = _currentFrame.throttleTps;
          var coolant = _currentFrame.coolantTempC;
          var mapKpa = _currentFrame.intakeMapKpa;
          var load = _currentFrame.engineLoad;
          var advance = _currentFrame.timingAdvance;
          var iat = _currentFrame.intakeAirTempC;
          var volts = _currentFrame.batteryVolts;

          switch (nextCmd) {
            case '010D':
              final parsedSpeed = Sirius34KwpParser.parseSpeedKmh(rawResp);
              if (parsedSpeed != null) {
                speed = parsedSpeed;
                gear = _gearTracker.update(
                  rpm: _currentFrame.rpm,
                  speedKmh: parsedSpeed,
                  now: DateTime.now(),
                );
              }
            case '0111':
              tps = Sirius34KwpParser.parseThrottleTps(rawResp) ?? tps;
            case '0105':
              coolant = Sirius34KwpParser.parseTemperatureC(rawResp, '4105') ??
                  coolant;
            case '010B':
              mapKpa = Sirius34KwpParser.parseMapKpa(rawResp) ?? mapKpa;
            case '0104':
              load = Sirius34KwpParser.parseEngineLoad(rawResp) ?? load;
            case '010E':
              advance =
                  Sirius34KwpParser.parseTimingAdvance(rawResp) ?? advance;
            case '010F':
              iat = Sirius34KwpParser.parseTemperatureC(rawResp, '410F') ?? iat;
            case 'ATRV':
              volts = Sirius34KwpParser.parseVoltage(rawResp) ?? volts;
          }

          _currentFrame = _currentFrame.copyWith(
            speedKmh: speed,
            estimatedGear: gear,
            throttleTps: tps,
            engineLoad: load,
            timingAdvance: advance,
            intakeMapKpa: mapKpa,
            coolantTempC: coolant,
            intakeAirTempC: iat,
            batteryVolts: volts,
            kLineHz: kLineHz,
            isSimulator: false,
            timestamp: DateTime.now(),
          );
          _emitCurrentFrame();

          if (cycleCount % 12 == 0) {
            _appendLog(
              'K-Line F4R (${kLineHz}Hz) -> ${coolant.toStringAsFixed(0)}°C | TPS:${tps.toStringAsFixed(0)}% | MAP:${mapKpa}kPa | ${volts.toStringAsFixed(1)}V',
            );
          }
        } else if (activeProfile == ObdPollingProfile.rsMonitorFast) {
          // Modo R.S. Monitor / Driving Eco: ciclo par = RPM rápido, ciclo impar = PIDs base + slots extra prioritarios
          const rsSecondary = <String>[
            '010D',
            '0111',
            '010D',
            '0111',
            '0104',
            '010B',
            '010D',
            '0111',
            '0105',
            '010E',
            '010D',
            '0111',
            '0104',
            '010F',
            'ATRV',
          ];
          bool isPidSupported(String pid) {
            return switch (pid) {
              '010D' => pid0DSupportedInRs,
              '0111' => pid11SupportedInRs,
              '010B' => pid0BSupportedInRs,
              '010E' => pid0ESupportedInRs,
              '010F' => pid0FSupportedInRs,
              _ => true,
            };
          }

          final activeExtras = _extraPriorityPids
              .where((p) => p != '010C' && isPidSupported(p))
              .toList(growable: false);
          final pollRpmThisTurn = cycleCount.isEven;
          String nextCmd;
          if (pollRpmThisTurn) {
            nextCmd = '010C';
          } else {
            final useExtraSlot = activeExtras.isNotEmpty && secondaryTurn.isOdd;
            secondaryTurn++;
            if (useExtraSlot) {
              nextCmd = activeExtras[extraSlotIndex % activeExtras.length];
              extraSlotIndex++;
            } else {
              nextCmd = rsSecondary[paramSlotIndex % rsSecondary.length];
              paramSlotIndex++;
              var tries = 0;
              while (!isPidSupported(nextCmd) && tries < rsSecondary.length) {
                nextCmd = rsSecondary[paramSlotIndex % rsSecondary.length];
                paramSlotIndex++;
                tries++;
              }
              if (!isPidSupported(nextCmd)) {
                nextCmd = '0104';
              }
            }
          }

          final isAt = nextCmd.startsWith('AT');
          final rawResp = await _sendCommandSerialized(
            isAt ? nextCmd : _pidCmd(nextCmd),
            timeoutMs: 900,
          );
          if (token != _sessionToken || !_pollingActive) break;

          if (_isTimeoutOrEmpty(rawResp)) {
            consecutiveTimeouts++;
            await maybeRevertStnP3OnTimeout();
            if (consecutiveTimeouts >= 4) {
              await _handleLinkLost(
                token,
                'Timeout consecutivo en R.S. Monitor OBD2. Reconectando...',
              );
              break;
            }
            continue;
          }

          consecutiveTimeouts = 0;
          consecutiveIoErrors = 0;

          if (!isAt && _isEcuUnavailableReply(rawResp)) {
            waitProbeCycle = 0;
            waitLineResetDone = false;
            await _enterEcuWaitingState(
              'ECU sin respuesta ($rawResp). En espera...',
              token: token,
            );
            await Future<void>.delayed(const Duration(milliseconds: 1200));
            continue;
          }

          responsesInWindow++;
          final kLineHz = _updateKLineHz(
            responsesInWindow: responsesInWindow,
            windowStart: windowStart,
            onReset: () {
              responsesInWindow = 0;
              windowStart = DateTime.now();
            },
          );

          final nowTs = DateTime.now();
          var rpmVal = _currentFrame.rpm;
          var speed = _currentFrame.speedKmh;
          var gear = _currentFrame.estimatedGear;
          var tps = _currentFrame.throttleTps;
          var coolant = _currentFrame.coolantTempC;
          var mapKpa = _currentFrame.intakeMapKpa;
          var advance = _currentFrame.timingAdvance;
          var load = _currentFrame.engineLoad;
          var iat = _currentFrame.intakeAirTempC;
          var volts = _currentFrame.batteryVolts;

          switch (nextCmd) {
            case '010C':
              rpmVal = Sirius34KwpParser.parseRpm(rawResp) ?? rpmVal;
              if (rpmVal < 300) rpmVal = 0.0;
              gear = _gearTracker.update(
                rpm: rpmVal,
                speedKmh: speed,
                now: nowTs,
              );
            case '010D':
              final spd = Sirius34KwpParser.parseSpeedKmh(rawResp);
              if (spd != null) {
                pid0DUnsupportedCount = 0;
                speed = spd;
                gear = _gearTracker.update(
                  rpm: rpmVal,
                  speedKmh: spd,
                  now: nowTs,
                );
              } else if (_isPidUnsupportedReply(rawResp)) {
                pid0DUnsupportedCount++;
                if (pid0DUnsupportedCount >= 3) {
                  pid0DSupportedInRs = false;
                  _appendLog(
                    'ECU sin PID 010D; velocidad usará respaldo GPS.',
                  );
                }
              }
            case '0111':
              final parsedTps = Sirius34KwpParser.parseThrottleTps(rawResp);
              if (parsedTps != null) {
                pid11UnsupportedCount = 0;
                tps = parsedTps;
              } else if (_isPidUnsupportedReply(rawResp)) {
                pid11UnsupportedCount++;
                if (pid11UnsupportedCount >= 3) {
                  pid11SupportedInRs = false;
                  _appendLog(
                    'ECU sin PID 0111; aceleración usará carga y cinemática.',
                  );
                }
              }
            case '010B':
              final parsedMap = Sirius34KwpParser.parseMapKpa(rawResp);
              if (parsedMap != null) {
                pid0BUnsupportedCount = 0;
                mapKpa = parsedMap;
              } else if (_isPidUnsupportedReply(rawResp)) {
                pid0BUnsupportedCount++;
                if (pid0BUnsupportedCount >= 3) {
                  pid0BSupportedInRs = false;
                  _appendLog('ECU sin PID 010B (MAP).');
                }
              }
            case '010E':
              final parsedAdv = Sirius34KwpParser.parseTimingAdvance(rawResp);
              if (parsedAdv != null) {
                pid0EUnsupportedCount = 0;
                advance = parsedAdv;
              } else if (_isPidUnsupportedReply(rawResp)) {
                pid0EUnsupportedCount++;
                if (pid0EUnsupportedCount >= 3) {
                  pid0ESupportedInRs = false;
                  _appendLog('ECU sin PID 010E (avance).');
                }
              }
            case '0105':
              coolant = Sirius34KwpParser.parseTemperatureC(rawResp, '4105') ??
                  coolant;
            case '0104':
              load = Sirius34KwpParser.parseEngineLoad(rawResp) ?? load;
            case '010F':
              final parsedIat =
                  Sirius34KwpParser.parseTemperatureC(rawResp, '410F');
              if (parsedIat != null) {
                pid0FUnsupportedCount = 0;
                iat = parsedIat;
              } else if (_isPidUnsupportedReply(rawResp)) {
                pid0FUnsupportedCount++;
                if (pid0FUnsupportedCount >= 3) {
                  pid0FSupportedInRs = false;
                  _appendLog('ECU sin PID 010F (IAT).');
                }
              }
            case 'ATRV':
              volts = Sirius34KwpParser.parseVoltage(rawResp) ?? volts;
          }

          _currentFrame = _currentFrame.copyWith(
            rpm: rpmVal,
            speedKmh: speed,
            estimatedGear: gear,
            throttleTps: tps,
            engineLoad: load,
            timingAdvance: advance,
            intakeMapKpa: mapKpa,
            coolantTempC: coolant,
            intakeAirTempC: iat,
            batteryVolts: volts,
            kLineHz: kLineHz,
            isSimulator: false,
            timestamp: nowTs,
          );
          _emitCurrentFrame();
        } else {
          final rawSpd = await _sendCommandSerialized(
            _pidCmd('010D'),
            timeoutMs: 900,
          );
          if (token != _sessionToken || !_pollingActive) break;

          if (_isTimeoutOrEmpty(rawSpd)) {
            consecutiveTimeouts++;
            if (consecutiveTimeouts >= 3) {
              await _handleLinkLost(
                token,
                'Conexión OBD2 perdida en segundo plano. Reconectando...',
              );
              break;
            }
          } else {
            consecutiveTimeouts = 0;
            consecutiveIoErrors = 0;
            if (_isEcuUnavailableReply(rawSpd)) {
              waitProbeCycle = 0;
              waitLineResetDone = false;
              await _enterEcuWaitingState(
                'ECU sin respuesta ($rawSpd). En espera...',
                token: token,
              );
            } else {
              final spd = Sirius34KwpParser.parseSpeedKmh(rawSpd);
              if (spd != null) {
                final nowTs = DateTime.now();
                _currentFrame = _currentFrame.copyWith(
                  speedKmh: spd,
                  estimatedGear: _gearTracker.update(
                    rpm: _currentFrame.rpm,
                    speedKmh: spd,
                    now: nowTs,
                  ),
                  kLineHz: 1,
                  isSimulator: false,
                  timestamp: nowTs,
                );
                _emitCurrentFrame();
              }
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 1200));
        }

        // Sincronización periódica de odómetro ECU (cada 60s en cualquier perfil)
        if (_ecuReady &&
            (pidA6Supported || pid31Supported) &&
            DateTime.now().difference(lastOdometerRefresh).inSeconds >= 60) {
          lastOdometerRefresh = DateTime.now();
          double? ecuOdoKm;
          int? distSinceClearKm;

          if (pidA6Supported) {
            final rawA6 = await _sendCommandSerialized(
              _pidCmd('01A6'),
              timeoutMs: 900,
            );
            if (token != _sessionToken || !_pollingActive) break;
            if (!_isTimeoutOrEmpty(rawA6) && !_isEcuUnavailableReply(rawA6)) {
              ecuOdoKm = Sirius34KwpParser.parseOdometerKm(rawA6);
              if (ecuOdoKm == null && _isPidUnsupportedReply(rawA6)) {
                pidA6Supported = false;
                _appendLog('ECU no soporta PID 01A6; probando PID 0131...');
              }
            }
          }

          if (ecuOdoKm == null && pid31Supported) {
            final raw31 = await _sendCommandSerialized(
              _pidCmd('0131'),
              timeoutMs: 900,
            );
            if (token != _sessionToken || !_pollingActive) break;
            if (!_isTimeoutOrEmpty(raw31) && !_isEcuUnavailableReply(raw31)) {
              distSinceClearKm =
                  Sirius34KwpParser.parseDistanceSinceCodesClearedKm(raw31);
              if (distSinceClearKm == null && _isPidUnsupportedReply(raw31)) {
                pid31Supported = false;
                _appendLog(
                  'ECU sin PID 01A6/0131; odómetro usa velocidad OBD2.',
                );
              }
            }
          }

          if (ecuOdoKm != null || distSinceClearKm != null) {
            _currentFrame = _currentFrame.copyWith(
              ecuOdometerKm: ecuOdoKm,
              ecuDistanceSinceClearKm: distSinceClearKm,
              isSimulator: false,
              timestamp: DateTime.now(),
            );
            _emitCurrentFrame();
            _appendLog(
              ecuOdoKm != null
                  ? 'ECU Odómetro (01A6): ${ecuOdoKm.toStringAsFixed(1)} km'
                  : 'ECU Distancia desde DTC (0131): $distSinceClearKm km',
            );
          }
        }
      } catch (e) {
        if (token != _sessionToken || !_pollingActive) break;
        consecutiveIoErrors++;
        final msg = e.toString().toLowerCase();
        final isFatalSocketError = msg.contains('desconectado') ||
            msg.contains('closed') ||
            msg.contains('cerrada') ||
            msg.contains('broken pipe') ||
            msg.contains('rfcomm_io_err') ||
            msg.contains('usb_io_err') ||
            consecutiveIoErrors >= 2;

        if (isFatalSocketError) {
          await _handleLinkLost(
            token,
            _activeTransport == ObdTransportType.usb
                ? 'Puerto USB OBD2 desconectado ($e). Reintentando reconexión...'
                : 'Socket Bluetooth OBD2 desconectado ($e). Reintentando reconexión...',
          );
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
  }

  bool _isEcuUnavailableReply(String raw) {
    final upper = raw.toUpperCase();
    return upper.contains('UNABLE') ||
        upper.contains('BUS INIT: ERROR') ||
        upper.contains('ERROR');
  }

  bool _isPidUnsupportedReply(String raw) {
    final compact = raw.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    return compact.contains('NODATA') ||
        compact.contains('7F0111') ||
        compact.contains('7F0112') ||
        compact == '?';
  }

  int _updateKLineHz({
    required int responsesInWindow,
    required DateTime windowStart,
    required VoidCallback onReset,
  }) {
    final elapsedWindowMs =
        DateTime.now().difference(windowStart).inMilliseconds;
    if (elapsedWindowMs >= 1000) {
      final hz =
          ((responsesInWindow * 1000) / elapsedWindowMs).round().clamp(1, 60);
      onReset();
      return hz;
    }
    return _currentFrame.kLineHz;
  }

  Future<void> _enterEcuWaitingState(
    String logMessage, {
    int? token,
  }) async {
    if (token != null && token != _sessionToken) return;
    _ecuReady = false;
    _turboConfigured = false;
    _activeRenaultProfile = null;
    if (logMessage.isNotEmpty) {
      _appendLog(logMessage);
    }
    _currentFrame = _currentFrame.copyWith(
      rpm: 0.0,
      speedKmh: 0,
      kLineHz: 0,
      timestamp: DateTime.now(),
    );
    _emitCurrentFrame();
    _setLinkStatus(ObdLinkStatus.adapterConnectedEcuWaiting);
  }

  Future<void> _handleLinkLost(int token, String reason) async {
    if (token != _sessionToken) return;
    _pollingActive = false;
    _ecuReady = false;
    _turboConfigured = false;
    _resetSessionCapabilities();
    _appendLog(reason);
    await _closeSocketSilently();
    _resetFrameToZero();
    _setLinkStatus(ObdLinkStatus.reconnecting);
  }

  Future<String> _sendCommandSerialized(
    String cmd, {
    int timeoutMs = 1200,
    int? expectedToken,
  }) {
    final completer = Completer<String>();
    _serialLock = _serialLock.then((_) async {
      if (expectedToken != null && expectedToken != _sessionToken) {
        completer.complete('TIMEOUT');
        return;
      }
      try {
        final resp = await _activeChannel.invokeMethod<String>(
          'sendCommand',
          <String, dynamic>{
            'command': cmd,
            'timeoutMs': timeoutMs,
          },
        ).timeout(Duration(milliseconds: timeoutMs + 800));
        completer.complete(resp ?? 'TIMEOUT');
      } catch (e) {
        completer.completeError(e);
      }
    }).catchError((_) {});
    return completer.future;
  }

  @override
  Future<List<Sirius34DtcFault>> readSirius34DtcCodes() async {
    if (!_ecuReady && _linkStatus != ObdLinkStatus.connectedEcuReady) {
      return const <Sirius34DtcFault>[];
    }
    _appendLog('TX: 03 (Consultando códigos de falla DTC reales en ECU...)');
    try {
      final raw = await _sendCommandSerialized('03', timeoutMs: 3000);
      _appendLog('RX Mode 03: $raw');
      final dtcs = Sirius34KwpParser.parseMode03Dtcs(raw);
      _appendLog(
        dtcs.isEmpty
            ? 'Modo 03 completado: 0 códigos de falla en la ECU.'
            : 'Modo 03 completado: ${dtcs.length} código(s) detectado(s).',
      );
      return dtcs;
    } catch (e) {
      _appendLog('Error al leer DTCs Modo 03: $e');
      return const <Sirius34DtcFault>[];
    }
  }

  @override
  Future<void> clearSirius34DtcCodes() async {
    if (!_ecuReady && _linkStatus != ObdLinkStatus.connectedEcuReady) return;
    _appendLog('TX: 04 (Borrado de códigos DTC en ECU)...');
    try {
      final raw = await _sendCommandSerialized('04', timeoutMs: 3000);
      _appendLog('RX Mode 04: $raw');
    } catch (e) {
      _appendLog('Error al borrar DTCs Modo 04: $e');
    }
  }

  @override
  Future<RenaultNativeScanResult> scanRenaultNativeBlocks() async {
    if (_linkStatus == ObdLinkStatus.disconnected ||
        _linkStatus == ObdLinkStatus.reconnecting) {
      return RenaultNativeScanResult(
        scannedAt: DateTime.now(),
        summaryText: 'Adaptador OBD2 desconectado. Conecta la ECU primero.',
      );
    }

    _scanInProgress = true;
    final prevHeaderChanged = _usingRenaultPhysicalHeader;
    var switchedHeaderDuringScan = false;
    RenaultEcuIdentity? identity;
    final discovered = <RenaultDiscoveredBlock>[];
    var usedPhysical = false;

    Future<void> scanIds(
      List<String> ids, {
      required String headerLabel,
    }) async {
      for (final lid in ids) {
        final raw = await _sendCommandSerialized(
          '21$lid',
          timeoutMs: 1100,
        );
        _appendLog('SCAN 21$lid [$headerLabel] => $raw');
        final payload =
            RenaultKwpRegistry.extractPositiveService21Payload(raw, lid);
        if (payload == null) continue;
        final hexJoined = payload
            .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
            .join(' ');
        final preview = hexJoined.length > 42
            ? '${hexJoined.substring(0, 42)}...'
            : hexJoined;
        if (lid == '80' && identity == null) {
          identity = RenaultEcuIdentity.parse(raw);
        }
        if (!discovered.any(
          (b) => b.localIdentifier == lid && b.headerUsed == headerLabel,
        )) {
          discovered.add(
            RenaultDiscoveredBlock(
              localIdentifier: lid,
              headerUsed: headerLabel,
              byteCount: payload.length,
              rawHex: hexJoined,
              previewHex: preview,
            ),
          );
        }
      }
    }

    try {
      await scanIds(
        RenaultKwpRegistry.discoveryLocalIds,
        headerLabel: _usingRenaultPhysicalHeader
            ? RenaultKwpRegistry.renaultEnginePhysicalHeader
            : 'DEFAULT',
      );

      if (discovered.isEmpty) {
        usedPhysical = true;
        switchedHeaderDuringScan = true;
        _usingRenaultPhysicalHeader = true;
        await _sendCommandSerialized(
          'ATSH ${RenaultKwpRegistry.renaultEnginePhysicalHeader}',
          timeoutMs: 700,
        );
        final sesResp = await _sendCommandSerialized(
          '10C0',
          timeoutMs: 1200,
        );
        _appendLog('SCAN 10C0 [817AF1] => $sesResp');
        await scanIds(
          const <String>['80', '01', '02', 'A0', 'A1', 'C0', 'DC'],
          headerLabel: RenaultKwpRegistry.renaultEnginePhysicalHeader,
        );
      }

      String? matchedProfileId = _activeRenaultProfile?.id;
      if (matchedProfileId == null && discovered.isNotEmpty) {
        final groundRpm = _currentFrame.rpm > 300 ? _currentFrame.rpm : null;
        final groundCoolant = _currentFrame.coolantTempC > -30
            ? _currentFrame.coolantTempC
            : null;
        for (final block in discovered) {
          for (final prof in RenaultKwpRegistry.builtInProfiles) {
            if (prof.normalizedLid != block.localIdentifier) continue;
            final sample = prof.parseResponse(
              '61${block.localIdentifier}${block.rawHex.replaceAll(' ', '')}',
            );
            if (sample != null &&
                RenaultKwpRegistry.matchesObdGroundTruth(
                  sample,
                  obdRpm: groundRpm,
                  obdCoolantC: groundCoolant,
                )) {
              matchedProfileId = prof.id;
              break;
            }
          }
          if (matchedProfileId != null) break;
        }
      }

      final summary = discovered.isEmpty
          ? 'Ningún bloque Servicio 21xx respondió en esta ECU (seguirá usando OBD-II Modo 01).'
          : 'Detectados ${discovered.length} bloque(s) KWP2000 (${discovered.map((b) => '21${b.localIdentifier}').join(', ')}).';

      return RenaultNativeScanResult(
        scannedAt: DateTime.now(),
        ecuIdentity: identity,
        discoveredBlocks: List<RenaultDiscoveredBlock>.unmodifiable(discovered),
        usedPhysicalHeader: usedPhysical,
        matchedProfileId: matchedProfileId,
        summaryText: summary,
      );
    } finally {
      if (switchedHeaderDuringScan ||
          (_usingRenaultPhysicalHeader && !prevHeaderChanged)) {
        try {
          await _sendCommandSerialized(
            'ATSH ${RenaultKwpRegistry.obdFunctionalHeader}',
            timeoutMs: 700,
          );
          _usingRenaultPhysicalHeader = false;
          await _sendCommandSerialized('ATSP5', timeoutMs: 700);
          await _sendCommandSerialized(_pidCmd('010C'), timeoutMs: 900);
        } catch (_) {}
      }
      _scanInProgress = false;
    }
  }

  @override
  Future<void> disconnect() async {
    _sessionToken++;
    _pollingActive = false;
    _ecuReady = false;
    _turboConfigured = false;
    _resetSessionCapabilities();
    _resetFrameToZero();
    _setLinkStatus(ObdLinkStatus.disconnected);
    await _closeSocketSilently();
    _appendLog(
      _activeTransport == ObdTransportType.usb
          ? 'Puerto USB Serial cerrado.'
          : 'Socket RFCOMM cerrado.',
    );
  }
}

// =============================================================================
// 2. SIMULADOR FÍSICO REALISTA DE PISTA: CLIO RS 172 TRACK SIMULATOR
// =============================================================================

class Clio172TrackSimulatorDataSource implements ObdDataSource {
  final StreamController<ObdTelemetryFrame> _telemetryController =
      StreamController<ObdTelemetryFrame>.broadcast();
  final StreamController<List<String>> _logController =
      StreamController<List<String>>.broadcast();
  final StreamController<ObdLinkStatus> _linkStatusController =
      StreamController<ObdLinkStatus>.broadcast();

  final List<String> _terminalLogs = <String>[];
  final List<Sirius34DtcFault> _simulatedDtcs = <Sirius34DtcFault>[
    Sirius34DtcFault(
      code: 'P0130',
      renaultDfCode: 'DF092 (Sonda Lambda Anterior)',
      description:
          'Circuito sensor O2 Banco 1 Sensor 1 (Colector 4-2-1 Clio 172)',
      subsystem: 'Control de Gases / Catalizador',
      detectedAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
    Sirius34DtcFault(
      code: 'P0010',
      renaultDfCode: 'DF119 (Solenoide Decalador Árbol de Levas VVT)',
      description:
          'Actuador de posición del árbol de levas de admisión F4R 736 (circuito abierto intermitente)',
      subsystem: 'Distribución Variable VVT',
      detectedAt: DateTime.now().subtract(const Duration(minutes: 45)),
    ),
  ];

  Timer? _physicsTimer;
  bool _connected = false;
  ObdPollingProfile _pollingProfile = ObdPollingProfile.rpmOnly;
  double _lapTimeSec = 0.0;
  double _coolantTempC = 65.0;
  bool _forceWarmOverride = false;
  ObdTelemetryFrame _currentFrame =
      ObdTelemetryFrame.initial(isSimulator: true);

  static const Map<int, double> _jc5KmhPer1000Rpm = <int, double>{
    1: 8.3,
    2: 13.7,
    3: 19.3,
    4: 24.8,
    5: 31.8,
  };

  @override
  Stream<ObdTelemetryFrame> get telemetryStream => _telemetryController.stream;

  @override
  Stream<List<String>> get rawTerminalLogStream => _logController.stream;

  @override
  Stream<ObdLinkStatus> get linkStatusStream => _linkStatusController.stream;

  @override
  ObdTelemetryFrame get currentFrame => _currentFrame;

  @override
  List<String> get currentLogs => List<String>.unmodifiable(_terminalLogs);

  @override
  ObdLinkStatus get currentLinkStatus =>
      _connected ? ObdLinkStatus.connectedEcuReady : ObdLinkStatus.disconnected;

  @override
  bool get isConnected => _connected;

  @override
  String get sourceName =>
      'Simulador Físico Circuito Clio 172 (F4R 736 / JC5-129)';

  @override
  void setPollingProfile(
    ObdPollingProfile profile, {
    bool includeExtendedPids = false,
    Set<String> extraPriorityPids = const <String>{},
  }) {
    _pollingProfile = profile;
  }

  void toggleColdWarmEngineDemo() {
    _forceWarmOverride = !_forceWarmOverride;
    _coolantTempC = _forceWarmOverride ? 89.5 : 66.0;
    _appendSimLog(
      _forceWarmOverride
          ? 'MODO PISTA CALIENTE ACTIVADO (89.5°C) -> Shift-Light Verde OEM 6,750 RPM / Corte 7,250 RPM'
          : 'MODO MOTOR FRÍO ACTIVADO (66.0°C) -> Protección F4R activa a 5,000 RPM',
    );
  }

  void _appendSimLog(String entry) {
    final stamp = DateTime.now().toIso8601String().substring(11, 19);
    _terminalLogs.insert(0, '[$stamp] $entry');
    if (_terminalLogs.length > 60) {
      _terminalLogs.removeLast();
    }
    if (!_logController.isClosed) {
      _logController.add(List<String>.unmodifiable(_terminalLogs));
    }
  }

  @override
  Future<void> connect({String? macAddress}) async {
    if (_connected) return;
    _connected = true;
    if (!_linkStatusController.isClosed) {
      _linkStatusController.add(ObdLinkStatus.connectedEcuReady);
    }

    _appendSimLog('INIT SIMULADOR ELM327 -> ATZ [ELM327 v1.5]');
    _appendSimLog('TX: ATE0 | ATL0 | ATS0 | ATH0 -> OK');
    _appendSimLog(
      'TX: ATSP5 (ISO 14230-4 KWP2000 Fast Init 10.4 kbps Pin 7) -> BUS INIT: OK',
    );

    var logCounter = 0;
    _physicsTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      _lapTimeSec += 0.033;
      if (_lapTimeSec > 46.0) {
        _lapTimeSec = 0.0;
      }

      if (!_forceWarmOverride) {
        if (_coolantTempC < 91.0) {
          _coolantTempC += 0.028;
        } else {
          _coolantTempC = 89.5 + 2.0 * math.sin(_lapTimeSec * 0.25);
        }
      }

      final frame = _computeTrackPhysicsFrame(_lapTimeSec, _coolantTempC);
      _currentFrame = frame;
      if (!_telemetryController.isClosed) {
        _telemetryController.add(frame);
      }

      logCounter++;
      if (logCounter % 25 == 0) {
        if (_pollingProfile == ObdPollingProfile.rpmOnly) {
          final rpmHex = (frame.rpm * 4)
              .round()
              .toRadixString(16)
              .toUpperCase()
              .padLeft(4, '0');
          _appendSimLog(
            'KWP2000 [010C1->410C$rpmHex] 100% RPM (${frame.kLineHz} Hz)',
          );
        } else {
          _appendSimLog(
            'KWP2000 [F4R PARAMS] ${frame.coolantTempC.toStringAsFixed(0)}°C | TPS:${frame.throttleTps.toStringAsFixed(0)}% | MAP:${frame.intakeMapKpa}kPa',
          );
        }
      }
    });
  }

  ObdTelemetryFrame _computeTrackPhysicsFrame(double t, double coolantC) {
    var gear = 1;
    var rpm = 1100.0;
    var tps = 5.0;

    if (t < 4.5) {
      gear = 1;
      final p = t / 4.5;
      rpm = 1600.0 + (5700.0 * math.pow(p, 0.88));
      tps = 98.5;
    } else if (t < 5.0) {
      gear = 2;
      final p = (t - 4.5) / 0.5;
      rpm = 7280.0 - (2450.0 * p);
      tps = 12.0;
    } else if (t < 11.5) {
      gear = 2;
      final p = (t - 5.0) / 6.5;
      rpm = 4830.0 + (2350.0 * p);
      tps = 100.0;
    } else if (t < 12.0) {
      gear = 3;
      final p = (t - 11.5) / 0.5;
      rpm = 7180.0 - (2080.0 * p);
      tps = 10.0;
    } else if (t < 20.5) {
      gear = 3;
      final p = (t - 12.0) / 8.5;
      rpm = 5100.0 + (2180.0 * p);
      tps = 100.0;
    } else if (t < 21.0) {
      gear = 4;
      final p = (t - 20.5) / 0.5;
      rpm = 7280.0 - (1700.0 * p);
      tps = 15.0;
    } else if (t < 30.0) {
      gear = 4;
      final p = (t - 21.0) / 9.0;
      rpm = 5580.0 + (1480.0 * p);
      tps = 99.2;
    } else if (t < 36.0) {
      gear = 5;
      final p = (t - 30.0) / 6.0;
      rpm = 5600.0 + (980.0 * p);
      tps = 96.0;
    } else if (t < 41.0) {
      final sub = t - 36.0;
      if (sub < 2.2) {
        gear = 4;
        final blip = math.sin(sub * math.pi / 2.2);
        rpm = 5200.0 + (1250.0 * blip);
        tps = 8.0 + (58.0 * blip);
      } else {
        gear = 3;
        final blip = math.sin((sub - 2.2) * math.pi / 2.8);
        rpm = 4800.0 + (1400.0 * blip);
        tps = 6.0 + (64.0 * blip);
      }
    } else {
      gear = 2;
      final p = (t - 41.0) / 5.0;
      rpm = 4200.0 + (2920.0 * p);
      tps = 45.0 + (55.0 * p);
    }

    if (rpm >= 7240.0) {
      rpm += 45.0 * math.sin(t * 95.0);
    }

    final kmhFactor = _jc5KmhPer1000Rpm[gear] ?? 15.0;
    final speedKmh = ((rpm / 1000.0) * kmhFactor).round().clamp(0, 238);
    final mapKpa = (26.0 + (tps * 0.75)).round().clamp(24, 102);
    final engineLoad = (tps * 0.88 + (rpm / 8000.0) * 12.0).clamp(14.0, 99.6);
    final timingAdvance = (6.0 + (rpm / 7250.0) * 26.0 - (tps > 90 ? 3.5 : 0.0))
        .clamp(-4.0, 34.5);
    final vvtActive = coolantC >= 75.0 &&
        rpm >= 5150.0 &&
        rpm <= 7080.0 &&
        engineLoad >= 50.0;
    final intakeAirTempC = 27.0 + 4.5 * math.sin(t * 0.15);
    final batteryVolts = 14.05 + 0.15 * math.cos(t * 0.8);

    return ObdTelemetryFrame(
      rpm: rpm.clamp(800.0, 7450.0),
      speedKmh: speedKmh,
      throttleTps: tps.clamp(0.0, 100.0),
      engineLoad: engineLoad,
      timingAdvance: timingAdvance,
      intakeMapKpa: mapKpa,
      coolantTempC: double.parse(coolantC.toStringAsFixed(1)),
      intakeAirTempC: double.parse(intakeAirTempC.toStringAsFixed(1)),
      batteryVolts: double.parse(batteryVolts.toStringAsFixed(2)),
      estimatedGear: gear,
      vvtDephaserActive: vvtActive,
      kLineHz: _pollingProfile == ObdPollingProfile.rpmOnly ? 14 : 9,
      activeProtocol: 'ISO 14230-4 KWP2000 (Simulador F4R 736 Sirius 34)',
      isSimulator: true,
      timestamp: DateTime.now(),
    );
  }

  @override
  Future<List<Sirius34DtcFault>> readSirius34DtcCodes() async {
    _appendSimLog(
      'TX: 03 -> RX: 43 02 01 30 00 10 (${_simulatedDtcs.length} DTCs en Sirius 34)',
    );
    return List<Sirius34DtcFault>.unmodifiable(_simulatedDtcs);
  }

  @override
  Future<void> clearSirius34DtcCodes() async {
    _simulatedDtcs.clear();
    _appendSimLog(
      'TX: 04 -> RX: 44 (Memoria de fallas Sirius 34 limpiada exitosamente)',
    );
  }

  @override
  Future<RenaultNativeScanResult> scanRenaultNativeBlocks() async {
    const raw80 = '61 80 82 00 16 15 42 02 13 82 00 05 68 12 01 00 45 00';
    final rpmUnits = (_currentFrame.rpm * 4).round().clamp(0, 65535);
    final coolantByte = (_currentFrame.coolantTempC.round() + 40).clamp(0, 255);
    final iatByte = (_currentFrame.intakeAirTempC.round() + 40).clamp(0, 255);
    final spdByte = _currentFrame.speedKmh.clamp(0, 255);
    final tpsByte =
        ((_currentFrame.throttleTps * 255) / 100).round().clamp(0, 255);
    final mapByte = _currentFrame.intakeMapKpa.clamp(0, 255);
    final voltByte = (_currentFrame.batteryVolts * 10).round().clamp(0, 255);
    final advByte =
        ((_currentFrame.timingAdvance + 64) * 2).round().clamp(0, 255);
    final blockBytes = <int>[
      (rpmUnits >> 8) & 0xFF,
      rpmUnits & 0xFF,
      coolantByte,
      iatByte,
      spdByte,
      tpsByte,
      mapByte,
      voltByte,
      advByte,
      0x00,
      0x00,
      0x00,
    ];
    final a0Hex = blockBytes
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    _appendSimLog('SCAN 2180 [SIM] => $raw80');
    _appendSimLog('SCAN 21A0 [SIM] => 61 A0 $a0Hex');

    return RenaultNativeScanResult(
      scannedAt: DateTime.now(),
      ecuIdentity: RenaultEcuIdentity.parse(raw80),
      discoveredBlocks: <RenaultDiscoveredBlock>[
        const RenaultDiscoveredBlock(
          localIdentifier: '80',
          headerUsed: 'SIMULATOR',
          byteCount: 16,
          rawHex: '82 00 16 15 42 02 13 82 00 05 68 12 01 00 45 00',
          previewHex: '82 00 16 15 42 02 13 82 00 05 68 12 01 00...',
        ),
        RenaultDiscoveredBlock(
          localIdentifier: 'A0',
          headerUsed: 'SIMULATOR',
          byteCount: blockBytes.length,
          rawHex: a0Hex,
          previewHex: a0Hex,
        ),
      ],
      usedPhysicalHeader: false,
      matchedProfileId: 'sirius34_21a0',
      summaryText:
          'Simulador Sirius 34: bloque nativo 21A0 verificado (12 bytes).',
    );
  }

  @override
  Future<void> disconnect() async {
    _physicsTimer?.cancel();
    _physicsTimer = null;
    _connected = false;
    if (!_linkStatusController.isClosed) {
      _linkStatusController.add(ObdLinkStatus.disconnected);
    }
  }
}
