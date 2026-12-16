import 'dart:convert';

import '../models/obd_telemetry_frame.dart';

/// Identificación nativa de ECU Renault vía Servicio KWP2000 `21 80` (`61 80 ...`).
class RenaultEcuIdentity {
  final String rawHex;
  final String? partNumber;
  final String? supplierCode;
  final String? supplierName;
  final String? hardwareNumber;
  final String? softwareVersion;
  final String? calibrationVersion;

  const RenaultEcuIdentity({
    required this.rawHex,
    this.partNumber,
    this.supplierCode,
    this.supplierName,
    this.hardwareNumber,
    this.softwareVersion,
    this.calibrationVersion,
  });

  static String _toHex(List<int> bytes, int start, int length) {
    final end = (start + length).clamp(0, bytes.length);
    return bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join();
  }

  static String _normalizeSupplierCode(String hex2Bytes) {
    final trimmed = hex2Bytes.replaceFirst(RegExp(r'^0+'), '');
    return trimmed.isEmpty ? hex2Bytes : trimmed;
  }

  static String? _supplierLabel(String? code) {
    if (code == null) return null;
    if (code == '213' || code == '0213') return 'Siemens';
    if (code == '001') return 'Bosch';
    if (code == '445') return 'Sagem / Valeo';
    return null;
  }

  /// Parsea respuestas KWP2000 `61 80 ...` tras limpieza de tokens ELM327.
  static RenaultEcuIdentity? parse(String rawResponse) {
    final payload = RenaultKwpRegistry.extractPositiveService21Payload(
      rawResponse,
      '80',
    );
    if (payload == null || payload.length < 4) return null;

    final rawHex = payload
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');

    String? partNumber;
    String? supplierCode;
    String? supplierName;
    String? hardwareNumber;
    String? softwareVersion;
    String? calibrationVersion;

    if (payload.length >= 5) {
      partNumber = _toHex(payload, 0, 5);
    }
    if (payload.length >= 7) {
      supplierCode = _normalizeSupplierCode(_toHex(payload, 5, 2));
      supplierName = _supplierLabel(supplierCode);
    }
    if (payload.length >= 12) {
      hardwareNumber = _toHex(payload, 7, 5);
    }
    if (payload.length >= 14) {
      softwareVersion = _toHex(payload, 12, 2);
    }
    if (payload.length >= 16) {
      calibrationVersion = _toHex(payload, 14, 2);
    }

    return RenaultEcuIdentity(
      rawHex: rawHex,
      partNumber: partNumber,
      supplierCode: supplierCode,
      supplierName: supplierName,
      hardwareNumber: hardwareNumber,
      softwareVersion: softwareVersion,
      calibrationVersion: calibrationVersion,
    );
  }

  String get displayLabel {
    final parts = <String>[];
    if (partNumber != null) parts.add('Ref $partNumber');
    if (supplierName != null) {
      parts.add('$supplierName ($supplierCode)');
    } else if (supplierCode != null) {
      parts.add('Prov $supplierCode');
    }
    if (softwareVersion != null) parts.add('SW $softwareVersion');
    if (calibrationVersion != null) parts.add('Cal $calibrationVersion');
    return parts.isEmpty ? rawHex : parts.join(' • ');
  }
}

/// Métricas decodificables dentro de un bloque nativo Renault Servicio `21 xx`.
enum RenaultKwpFieldType {
  rpm,
  speedKmh,
  coolantTempC,
  intakeAirTempC,
  throttleTps,
  intakeMapKpa,
  timingAdvance,
  batteryVolts,
  engineLoad,
  fuelLevelPct,
  oilTempC,
  knockRetard,
}

/// Especificación declarativa de un campo binario dentro de la respuesta `61 <LID>`.
class RenaultKwpFieldSpec {
  final RenaultKwpFieldType field;
  final int byteOffset;
  final int byteLength;
  final bool signed;
  final double scale;
  final double offset;
  final double minValid;
  final double maxValid;

  const RenaultKwpFieldSpec({
    required this.field,
    required this.byteOffset,
    this.byteLength = 1,
    this.signed = false,
    this.scale = 1.0,
    this.offset = 0.0,
    this.minValid = -1000.0,
    this.maxValid = 20000.0,
  });

  double? decode(List<int> payload) {
    if (byteOffset < 0 || (byteLength != 1 && byteLength != 2)) {
      return null;
    }
    if (byteOffset + byteLength > payload.length) {
      return null;
    }

    int raw;
    if (byteLength == 1) {
      raw = payload[byteOffset] & 0xFF;
      if (signed && raw >= 0x80) {
        raw -= 0x100;
      }
    } else {
      raw = ((payload[byteOffset] & 0xFF) << 8) |
          (payload[byteOffset + 1] & 0xFF);
      if (signed && raw >= 0x8000) {
        raw -= 0x10000;
      }
    }

    final val = (raw * scale) + offset;
    if (!val.isFinite || val < minValid || val > maxValid) {
      return null;
    }
    return val;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'field': field.name,
        'byteOffset': byteOffset,
        'byteLength': byteLength,
        'signed': signed,
        'scale': scale,
        'offset': offset,
        'minValid': minValid,
        'maxValid': maxValid,
      };

  factory RenaultKwpFieldSpec.fromJson(Map<String, dynamic> json) {
    final fieldName = json['field'] as String? ?? '';
    final field = RenaultKwpFieldType.values.firstWhere(
      (f) => f.name == fieldName,
      orElse: () => RenaultKwpFieldType.rpm,
    );
    return RenaultKwpFieldSpec(
      field: field,
      byteOffset: (json['byteOffset'] as num?)?.toInt() ?? 0,
      byteLength: (json['byteLength'] as num?)?.toInt() ?? 1,
      signed: json['signed'] as bool? ?? false,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      offset: (json['offset'] as num?)?.toDouble() ?? 0.0,
      minValid: (json['minValid'] as num?)?.toDouble() ?? -1000.0,
      maxValid: (json['maxValid'] as num?)?.toDouble() ?? 20000.0,
    );
  }
}

/// Perfil de decodificación para un Local Identifier `21 <LID>` de ECU Renault.
class RenaultKwpBlockProfile {
  final String id;
  final String name;
  final String localIdentifier;
  final String? headerHex;
  final String? initCommand;
  final int minPayloadBytes;
  final List<RenaultKwpFieldSpec> fields;

  const RenaultKwpBlockProfile({
    required this.id,
    required this.name,
    required this.localIdentifier,
    this.headerHex,
    this.initCommand,
    this.minPayloadBytes = 4,
    required this.fields,
  });

  String get normalizedLid =>
      localIdentifier.trim().toUpperCase().padLeft(2, '0');

  RenaultNativeBlockSample? parseResponse(String rawHex) {
    final lid = normalizedLid;
    final payload = RenaultKwpRegistry.extractPositiveService21Payload(
      rawHex,
      lid,
    );
    if (payload == null || payload.length < minPayloadBytes) {
      return null;
    }

    final decoded = <RenaultKwpFieldType, double>{};
    for (final spec in fields) {
      final value = spec.decode(payload);
      if (value != null) {
        decoded[spec.field] = value;
      }
    }
    if (decoded.isEmpty) {
      return null;
    }

    final rawPayloadHex = payload
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');

    return RenaultNativeBlockSample(
      profileId: id,
      localIdentifier: lid,
      rawPayloadHex: rawPayloadHex,
      values: Map<RenaultKwpFieldType, double>.unmodifiable(decoded),
      timestamp: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'localIdentifier': normalizedLid,
        if (headerHex != null) 'headerHex': headerHex,
        if (initCommand != null) 'initCommand': initCommand,
        'minPayloadBytes': minPayloadBytes,
        'fields': fields.map((f) => f.toJson()).toList(),
      };

  factory RenaultKwpBlockProfile.fromJson(Map<String, dynamic> json) {
    final rawFields = json['fields'] as List<dynamic>? ?? const <dynamic>[];
    final parsedFields = rawFields
        .whereType<Map<String, dynamic>>()
        .map(RenaultKwpFieldSpec.fromJson)
        .toList();
    return RenaultKwpBlockProfile(
      id: (json['id'] as String? ?? 'custom_21xx').trim(),
      name: (json['name'] as String? ?? 'Custom Renault 21xx').trim(),
      localIdentifier: (json['localIdentifier'] as String? ?? 'A0')
          .trim()
          .toUpperCase()
          .padLeft(2, '0'),
      headerHex: (json['headerHex'] as String?)?.trim().toUpperCase(),
      initCommand: (json['initCommand'] as String?)?.trim().toUpperCase(),
      minPayloadBytes: (json['minPayloadBytes'] as num?)?.toInt() ?? 4,
      fields: parsedFields,
    );
  }
}

/// Muestra decodificada de un bloque Renault KWP2000 Servicio `21 xx`.
class RenaultNativeBlockSample {
  final String profileId;
  final String localIdentifier;
  final String rawPayloadHex;
  final Map<RenaultKwpFieldType, double> values;
  final DateTime timestamp;

  const RenaultNativeBlockSample({
    required this.profileId,
    required this.localIdentifier,
    required this.rawPayloadHex,
    required this.values,
    required this.timestamp,
  });

  double? get rpm => values[RenaultKwpFieldType.rpm];
  double? get speedKmh => values[RenaultKwpFieldType.speedKmh];
  double? get coolantTempC => values[RenaultKwpFieldType.coolantTempC];
  double? get intakeAirTempC => values[RenaultKwpFieldType.intakeAirTempC];
  double? get throttleTps => values[RenaultKwpFieldType.throttleTps];
  double? get intakeMapKpa => values[RenaultKwpFieldType.intakeMapKpa];
  double? get timingAdvance => values[RenaultKwpFieldType.timingAdvance];
  double? get batteryVolts => values[RenaultKwpFieldType.batteryVolts];
  double? get engineLoad => values[RenaultKwpFieldType.engineLoad];
  double? get fuelLevelPct => values[RenaultKwpFieldType.fuelLevelPct];
  double? get oilTempC => values[RenaultKwpFieldType.oilTempC];
  double? get knockRetard => values[RenaultKwpFieldType.knockRetard];

  static int _estimateGearJc5129(double rpmVal, int speedVal) {
    if (speedVal <= 2 || rpmVal < 800) return 0;
    final kmhPer1k = speedVal / (rpmVal / 1000.0);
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
    return bestGear;
  }

  /// Combina los campos presentes en el bloque con el último frame OBD-II.
  ObdTelemetryFrame applyToFrame(
    ObdTelemetryFrame base, {
    required int kLineHz,
  }) {
    final nextRpm = rpm ?? base.rpm;
    final nextSpeed =
        speedKmh != null ? speedKmh!.round().clamp(0, 300) : base.speedKmh;
    final nextTps =
        throttleTps != null ? throttleTps!.clamp(0.0, 100.0) : base.throttleTps;
    final nextLoad =
        engineLoad != null ? engineLoad!.clamp(0.0, 100.0) : base.engineLoad;
    final nextAdvance = timingAdvance ?? base.timingAdvance;
    final nextMap = intakeMapKpa != null
        ? intakeMapKpa!.round().clamp(0, 300)
        : base.intakeMapKpa;
    final nextCoolant = coolantTempC ?? base.coolantTempC;
    final nextIat = intakeAirTempC ?? base.intakeAirTempC;
    final nextVolts = batteryVolts ?? base.batteryVolts;

    final gear = _estimateGearJc5129(nextRpm, nextSpeed);
    final vvtOn = nextCoolant >= 75.0 && nextRpm >= 5150.0 && nextRpm <= 7100.0;

    return base.copyWith(
      rpm: nextRpm,
      speedKmh: nextSpeed,
      throttleTps: nextTps,
      engineLoad: nextLoad,
      timingAdvance: nextAdvance,
      intakeMapKpa: nextMap,
      coolantTempC: nextCoolant,
      intakeAirTempC: nextIat,
      batteryVolts: nextVolts,
      estimatedGear: gear,
      vvtDephaserActive: vvtOn,
      kLineHz: kLineHz,
      isSimulator: base.isSimulator,
      timestamp: timestamp,
    );
  }
}

/// Bloque descubierto durante un escaneo KWP2000 Servicio `21 xx`.
class RenaultDiscoveredBlock {
  final String localIdentifier;
  final String headerUsed;
  final int byteCount;
  final String rawHex;
  final String previewHex;

  const RenaultDiscoveredBlock({
    required this.localIdentifier,
    required this.headerUsed,
    required this.byteCount,
    required this.rawHex,
    required this.previewHex,
  });
}

/// Resultado completo del escaneo de bloques nativos Renault (`21 xx`).
class RenaultNativeScanResult {
  final DateTime scannedAt;
  final RenaultEcuIdentity? ecuIdentity;
  final List<RenaultDiscoveredBlock> discoveredBlocks;
  final bool usedPhysicalHeader;
  final String? matchedProfileId;
  final String summaryText;

  const RenaultNativeScanResult({
    required this.scannedAt,
    this.ecuIdentity,
    this.discoveredBlocks = const <RenaultDiscoveredBlock>[],
    this.usedPhysicalHeader = false,
    this.matchedProfileId,
    required this.summaryText,
  });

  bool get hasAnyBlocks => ecuIdentity != null || discoveredBlocks.isNotEmpty;

  /// Genera un reporte estructurado listo para copiar al portapapeles.
  String toShareableReport() {
    final buf = StringBuffer()
      ..writeln('=== RS Digital Cockpit · Renault KWP2000 (Service 21) ===')
      ..writeln('Timestamp: ${scannedAt.toIso8601String()}')
      ..writeln('Physical Header Tried: $usedPhysicalHeader')
      ..writeln('Matched Profile: ${matchedProfileId ?? "none (OBD Mode 01)"}');
    if (ecuIdentity != null) {
      buf.writeln('ECU 2180 ID: ${ecuIdentity!.displayLabel}');
      buf.writeln('ECU 2180 RAW: ${ecuIdentity!.rawHex}');
    } else {
      buf.writeln('ECU 2180 ID: no response');
    }
    buf.writeln('Discovered Blocks (${discoveredBlocks.length}):');
    for (final b in discoveredBlocks) {
      buf.writeln(
        '  - 21 ${b.localIdentifier} [HDR ${b.headerUsed}] (${b.byteCount}B): ${b.rawHex}',
      );
    }
    buf.writeln('Summary: $summaryText');
    return buf.toString().trimRight();
  }
}

/// Registro, utilidades hexadecimales y validación cruzada de bloques Renault KWP2000.
class RenaultKwpRegistry {
  const RenaultKwpRegistry._();

  static const List<String> discoveryLocalIds = <String>[
    '80',
    '01',
    '02',
    '03',
    '04',
    'A0',
    'A1',
    'A2',
    'C0',
    'DC',
  ];

  static const String renaultEnginePhysicalHeader = '817AF1';
  static const String obdFunctionalHeader = '8110F1';

  static const List<String> _elmNoiseTokens = <String>[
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

  static String stripElmNoiseToHex(String raw) {
    var upper = raw.toUpperCase();
    for (final token in _elmNoiseTokens) {
      upper = upper.replaceAll(token, ' ');
    }
    return upper.replaceAll(RegExp(r'[^0-9A-F]'), '');
  }

  /// Determina si una respuesta a `21 xx` corresponde a rechazo o fallo KWP/ELM.
  static bool isNegativeService21Reply(String raw) {
    final upper = raw.trim().toUpperCase();
    if (upper.isEmpty) return true;
    if (upper.contains('NO DATA') ||
        upper.contains('ERROR') ||
        upper.contains('TIMEOUT') ||
        upper.contains('UNABLE') ||
        upper.contains('STOPPED') ||
        upper.contains('?')) {
      return true;
    }
    final compact = upper.replaceAll(RegExp(r'\s+'), '');
    return compact.contains('NODATA') || compact.contains('7F21');
  }

  /// Extrae los bytes posteriores al encabezado positivo `61 <LID>`.
  static List<int>? extractPositiveService21Payload(
    String raw,
    String lid,
  ) {
    if (isNegativeService21Reply(raw)) return null;
    final normalizedLid = lid.trim().toUpperCase().padLeft(2, '0');
    final cleanHex = stripElmNoiseToHex(raw);
    if (cleanHex.length < 4) return null;

    final marker = '61$normalizedLid';
    var matchIdx = -1;
    var searchFrom = 0;
    while (searchFrom <= cleanHex.length - 4) {
      final candidate = cleanHex.indexOf(marker, searchFrom);
      if (candidate == -1) break;
      if (candidate.isEven) {
        matchIdx = candidate;
        break;
      }
      searchFrom = candidate + 1;
    }
    if (matchIdx == -1) {
      matchIdx = cleanHex.indexOf(marker);
      if (matchIdx == -1) return null;
    }

    var payloadHex = cleanHex.substring(matchIdx + 4);
    if (payloadHex.isEmpty) return const <int>[];
    if (payloadHex.length.isOdd) {
      payloadHex = payloadHex.substring(0, payloadHex.length - 1);
    }

    final bytes = <int>[];
    for (var i = 0; i + 2 <= payloadHex.length; i += 2) {
      final parsed = int.tryParse(payloadHex.substring(i, i + 2), radix: 16);
      if (parsed == null) return null;
      bytes.add(parsed);
    }
    return bytes;
  }

  /// Perfiles candidatos para ECU Siemens Sirius 34 (siempre validados contra OBD Mode 01 antes de usarse).
  static List<RenaultKwpBlockProfile> get builtInProfiles =>
      const <RenaultKwpBlockProfile>[
        RenaultKwpBlockProfile(
          id: 'sirius34_21a0',
          name: 'Sirius 34 Block 21A0 (DDT2000)',
          localIdentifier: 'A0',
          headerHex: null,
          initCommand: null,
          minPayloadBytes: 12,
          fields: <RenaultKwpFieldSpec>[
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.rpm,
              byteOffset: 0,
              byteLength: 2,
              scale: 0.25,
              minValid: 0.0,
              maxValid: 8500.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.coolantTempC,
              byteOffset: 2,
              byteLength: 1,
              offset: -40.0,
              minValid: -40.0,
              maxValid: 150.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.intakeAirTempC,
              byteOffset: 3,
              byteLength: 1,
              offset: -40.0,
              minValid: -40.0,
              maxValid: 120.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.speedKmh,
              byteOffset: 4,
              byteLength: 1,
              scale: 1.0,
              minValid: 0.0,
              maxValid: 260.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.throttleTps,
              byteOffset: 5,
              byteLength: 1,
              scale: 100.0 / 255.0,
              minValid: 0.0,
              maxValid: 100.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.intakeMapKpa,
              byteOffset: 6,
              byteLength: 1,
              scale: 1.0,
              minValid: 5.0,
              maxValid: 250.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.batteryVolts,
              byteOffset: 7,
              byteLength: 1,
              scale: 0.1,
              minValid: 7.0,
              maxValid: 19.5,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.timingAdvance,
              byteOffset: 8,
              byteLength: 1,
              scale: 0.5,
              offset: -64.0,
              minValid: -64.0,
              maxValid: 63.5,
            ),
          ],
        ),
        RenaultKwpBlockProfile(
          id: 'sirius34_2101',
          name: 'Sirius 34 Block 2101 (Live Params)',
          localIdentifier: '01',
          headerHex: null,
          initCommand: null,
          minPayloadBytes: 8,
          fields: <RenaultKwpFieldSpec>[
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.rpm,
              byteOffset: 0,
              byteLength: 2,
              scale: 0.25,
              minValid: 0.0,
              maxValid: 8500.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.coolantTempC,
              byteOffset: 2,
              byteLength: 1,
              offset: -40.0,
              minValid: -40.0,
              maxValid: 150.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.speedKmh,
              byteOffset: 3,
              byteLength: 1,
              scale: 1.0,
              minValid: 0.0,
              maxValid: 260.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.throttleTps,
              byteOffset: 4,
              byteLength: 1,
              scale: 100.0 / 255.0,
              minValid: 0.0,
              maxValid: 100.0,
            ),
            RenaultKwpFieldSpec(
              field: RenaultKwpFieldType.batteryVolts,
              byteOffset: 5,
              byteLength: 1,
              scale: 0.1,
              minValid: 7.0,
              maxValid: 19.5,
            ),
          ],
        ),
      ];

  /// Verifica que las métricas clave coincidan con lecturas OBD-II reales antes de activar el perfil.
  static bool matchesObdGroundTruth(
    RenaultNativeBlockSample sample, {
    double? obdRpm,
    double? obdCoolantC,
  }) {
    var checksPassed = 0;

    if (obdRpm != null && obdRpm > 300.0 && sample.rpm != null) {
      if ((sample.rpm! - obdRpm).abs() > 150.0) {
        return false;
      }
      checksPassed++;
    }

    if (obdCoolantC != null &&
        obdCoolantC > -30.0 &&
        sample.coolantTempC != null) {
      if ((sample.coolantTempC! - obdCoolantC).abs() > 5.0) {
        return false;
      }
      checksPassed++;
    }

    return checksPassed > 0;
  }

  /// Decodifica una definición JSON personalizada para un bloque `21 xx`.
  static RenaultKwpBlockProfile? parseCustomProfileJson(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final profile = RenaultKwpBlockProfile.fromJson(decoded);
      if (profile.fields.isEmpty) return null;
      return profile;
    } catch (_) {
      return null;
    }
  }
}
