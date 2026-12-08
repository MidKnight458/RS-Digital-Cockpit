import 'package:flutter/material.dart';
import '../../../core/l10n/app_l10n.dart';

/// Configuración editable del motor F4R 736 y límites del Shift-Light.
class VehicleEngineConfig {
  final String vehicleName;
  final String plateOrVin;
  final double coldTempThresholdC;
  final double coldRpmLimit;
  final double vvtActivationRpm;
  final double shiftLightRpm;
  final double redlineRpm;

  const VehicleEngineConfig({
    this.vehicleName = 'Renault Clio II RS 172 Fase 2',
    this.plateOrVin = 'F4R 736 • JC5-129',
    this.coldTempThresholdC = 75.0,
    this.coldRpmLimit = 5000.0,
    this.vvtActivationRpm = 5150.0,
    this.shiftLightRpm = 6750.0,
    this.redlineRpm = 7250.0,
  });

  static const VehicleEngineConfig oemF4r736 = VehicleEngineConfig();

  VehicleEngineConfig normalized() {
    final safeColdTemp = coldTempThresholdC.clamp(60.0, 85.0);
    final safeColdRpm = coldRpmLimit.clamp(3500.0, 6000.0);
    final safeVvt = vvtActivationRpm.clamp(4500.0, 6000.0);
    final safeRedline = redlineRpm.clamp(6200.0, 7800.0);
    final maxShift = (safeRedline - 250.0).clamp(5500.0, 7400.0);
    final safeShift = shiftLightRpm.clamp(5500.0, maxShift);

    return VehicleEngineConfig(
      vehicleName: vehicleName.trim().isEmpty
          ? oemF4r736.vehicleName
          : vehicleName.trim(),
      plateOrVin:
          plateOrVin.trim().isEmpty ? oemF4r736.plateOrVin : plateOrVin.trim(),
      coldTempThresholdC: safeColdTemp,
      coldRpmLimit: safeColdRpm,
      vvtActivationRpm: safeVvt,
      shiftLightRpm: safeShift,
      redlineRpm: safeRedline,
    );
  }

  VehicleEngineConfig copyWith({
    String? vehicleName,
    String? plateOrVin,
    double? coldTempThresholdC,
    double? coldRpmLimit,
    double? vvtActivationRpm,
    double? shiftLightRpm,
    double? redlineRpm,
  }) {
    return VehicleEngineConfig(
      vehicleName: vehicleName ?? this.vehicleName,
      plateOrVin: plateOrVin ?? this.plateOrVin,
      coldTempThresholdC: coldTempThresholdC ?? this.coldTempThresholdC,
      coldRpmLimit: coldRpmLimit ?? this.coldRpmLimit,
      vvtActivationRpm: vvtActivationRpm ?? this.vvtActivationRpm,
      shiftLightRpm: shiftLightRpm ?? this.shiftLightRpm,
      redlineRpm: redlineRpm ?? this.redlineRpm,
    ).normalized();
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'vehicleName': vehicleName,
        'plateOrVin': plateOrVin,
        'coldTempThresholdC': coldTempThresholdC,
        'coldRpmLimit': coldRpmLimit,
        'vvtActivationRpm': vvtActivationRpm,
        'shiftLightRpm': shiftLightRpm,
        'redlineRpm': redlineRpm,
      };

  factory VehicleEngineConfig.fromJson(Map<String, dynamic> json) {
    return VehicleEngineConfig(
      vehicleName: json['vehicleName'] as String? ?? oemF4r736.vehicleName,
      plateOrVin: json['plateOrVin'] as String? ?? oemF4r736.plateOrVin,
      coldTempThresholdC:
          (json['coldTempThresholdC'] as num?)?.toDouble() ?? 75.0,
      coldRpmLimit: (json['coldRpmLimit'] as num?)?.toDouble() ?? 5000.0,
      vvtActivationRpm:
          (json['vvtActivationRpm'] as num?)?.toDouble() ?? 5150.0,
      shiftLightRpm: (json['shiftLightRpm'] as num?)?.toDouble() ?? 6750.0,
      redlineRpm: (json['redlineRpm'] as num?)?.toDouble() ?? 7250.0,
    ).normalized();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VehicleEngineConfig &&
        other.vehicleName == vehicleName &&
        other.plateOrVin == plateOrVin &&
        other.coldTempThresholdC == coldTempThresholdC &&
        other.coldRpmLimit == coldRpmLimit &&
        other.vvtActivationRpm == vvtActivationRpm &&
        other.shiftLightRpm == shiftLightRpm &&
        other.redlineRpm == redlineRpm;
  }

  @override
  int get hashCode => Object.hash(
        vehicleName,
        plateOrVin,
        coldTempThresholdC,
        coldRpmLimit,
        vvtActivationRpm,
        shiftLightRpm,
        redlineRpm,
      );
}

/// Categorías de mantenimiento en bitácora del vehículo.
enum MaintenanceCategory {
  oil('oil', 'Aceite 5W40 Sintético', Icons.oil_barrel_rounded),
  sparkPlugs('plugs', 'Bujías / Encendido', Icons.bolt_rounded),
  timingBelt('belt', 'Distribución + Polea VVT', Icons.settings_rounded),
  brakes('brakes', 'Frenos', Icons.album_rounded),
  tires('tires', 'Llantas / Alineación', Icons.tire_repair_rounded),
  other('other', 'Otro servicio', Icons.build_rounded);

  final String syncKey;
  final String label;
  final IconData icon;

  const MaintenanceCategory(this.syncKey, this.label, this.icon);

  String localizedLabel(AppL10n l10n) => switch (this) {
        MaintenanceCategory.oil =>
          l10n.pick('Aceite 5W40 Sintético', '5W40 Synthetic Oil'),
        MaintenanceCategory.sparkPlugs =>
          l10n.pick('Bujías / Encendido', 'Spark Plugs / Ignition'),
        MaintenanceCategory.timingBelt =>
          l10n.pick('Distribución + Polea VVT', 'Timing Belt + VVT Pulley'),
        MaintenanceCategory.brakes => l10n.pick('Frenos', 'Brakes'),
        MaintenanceCategory.tires =>
          l10n.pick('Llantas / Alineación', 'Tires / Alignment'),
        MaintenanceCategory.other =>
          l10n.pick('Otro servicio', 'Other service'),
      };

  bool get syncsWithServiceTracker =>
      this == MaintenanceCategory.oil ||
      this == MaintenanceCategory.sparkPlugs ||
      this == MaintenanceCategory.timingBelt;

  static MaintenanceCategory fromSyncKey(String? key) {
    return MaintenanceCategory.values.firstWhere(
      (c) => c.syncKey == key || c.name == key,
      orElse: () => MaintenanceCategory.other,
    );
  }
}

/// Registro histórico de un servicio o mantenimiento realizado al vehículo.
class MaintenanceLogEntry {
  final String id;
  final MaintenanceCategory category;
  final String title;
  final double odometerKm;
  final DateTime date;
  final String notes;
  final double? costMxn;

  const MaintenanceLogEntry({
    required this.id,
    required this.category,
    required this.title,
    required this.odometerKm,
    required this.date,
    this.notes = '',
    this.costMxn,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'category': category.syncKey,
        'title': title,
        'odometerKm': odometerKm,
        'date': date.toIso8601String(),
        'notes': notes,
        'costMxn': costMxn,
      };

  factory MaintenanceLogEntry.fromJson(Map<String, dynamic> json) {
    return MaintenanceLogEntry(
      id: json['id'] as String? ?? '',
      category: MaintenanceCategory.fromSyncKey(json['category'] as String?),
      title: json['title'] as String? ?? 'Servicio F4R',
      odometerKm: (json['odometerKm'] as num?)?.toDouble() ?? 0.0,
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      notes: json['notes'] as String? ?? '',
      costMxn: (json['costMxn'] as num?)?.toDouble(),
    );
  }
}

/// Registro individual de carga de combustible.
class FuelLogEntry {
  final String id;
  final DateTime date;
  final double odometerKm;
  final double liters;
  final double? totalCostMxn;
  final bool fullTank;
  final String notes;

  const FuelLogEntry({
    required this.id,
    required this.date,
    required this.odometerKm,
    required this.liters,
    this.totalCostMxn,
    this.fullTank = true,
    this.notes = '',
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'date': date.toIso8601String(),
        'odometerKm': odometerKm,
        'liters': liters,
        'totalCostMxn': totalCostMxn,
        'fullTank': fullTank,
        'notes': notes,
      };

  factory FuelLogEntry.fromJson(Map<String, dynamic> json) {
    return FuelLogEntry(
      id: json['id'] as String? ?? '',
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      odometerKm: (json['odometerKm'] as num?)?.toDouble() ?? 0.0,
      liters: (json['liters'] as num?)?.toDouble() ?? 0.0,
      totalCostMxn: (json['totalCostMxn'] as num?)?.toDouble(),
      fullTank: json['fullTank'] as bool? ?? true,
      notes: json['notes'] as String? ?? '',
    );
  }
}

/// Resumen determinista del rendimiento de combustible y gasto acumulado.
class FuelEfficiencySummary {
  final double? lastKmPerLiter;
  final double? averageKmPerLiter;
  final double totalLiters;
  final double totalFuelSpentMxn;
  final double? costPerKmMxn;
  final Map<String, double> perEntryKmPerLiter;

  const FuelEfficiencySummary({
    this.lastKmPerLiter,
    this.averageKmPerLiter,
    this.totalLiters = 0.0,
    this.totalFuelSpentMxn = 0.0,
    this.costPerKmMxn,
    this.perEntryKmPerLiter = const <String, double>{},
  });

  factory FuelEfficiencySummary.fromLogs(List<FuelLogEntry> logs) {
    if (logs.isEmpty) {
      return const FuelEfficiencySummary();
    }

    final asc = List<FuelLogEntry>.from(logs)
      ..sort((a, b) => a.odometerKm.compareTo(b.odometerKm));

    var totalLiters = 0.0;
    var totalSpent = 0.0;
    for (final entry in asc) {
      totalLiters += entry.liters;
      totalSpent += entry.totalCostMxn ?? 0.0;
    }

    final perEntry = <String, double>{};
    double? lastKml;
    var sumDeltaKm = 0.0;
    var sumLitersForAvg = 0.0;
    var sumCostForAvg = 0.0;

    for (var i = 1; i < asc.length; i++) {
      final prev = asc[i - 1];
      final curr = asc[i];
      final deltaKm = curr.odometerKm - prev.odometerKm;
      if (deltaKm > 0 && curr.liters > 0 && curr.fullTank) {
        final kml = deltaKm / curr.liters;
        perEntry[curr.id] = kml;
        lastKml = kml;
        sumDeltaKm += deltaKm;
        sumLitersForAvg += curr.liters;
        sumCostForAvg += curr.totalCostMxn ?? 0.0;
      }
    }

    final avgKml = sumLitersForAvg > 0 ? sumDeltaKm / sumLitersForAvg : null;
    final costPerKm =
        sumDeltaKm > 0 && sumCostForAvg > 0 ? sumCostForAvg / sumDeltaKm : null;

    return FuelEfficiencySummary(
      lastKmPerLiter: lastKml,
      averageKmPerLiter: avgKml,
      totalLiters: totalLiters,
      totalFuelSpentMxn: totalSpent,
      costPerKmMxn: costPerKm,
      perEntryKmPerLiter: perEntry,
    );
  }
}
