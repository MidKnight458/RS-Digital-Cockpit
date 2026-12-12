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
  final double fuelTankCapacityLiters;

  const VehicleEngineConfig({
    this.vehicleName = 'Renault Clio II RS 172 Fase 2',
    this.plateOrVin = 'F4R 736 • JC5-129',
    this.coldTempThresholdC = 75.0,
    this.coldRpmLimit = 5000.0,
    this.vvtActivationRpm = 5150.0,
    this.shiftLightRpm = 6750.0,
    this.redlineRpm = 7250.0,
    this.fuelTankCapacityLiters = 50.0,
  });

  static const VehicleEngineConfig oemF4r736 = VehicleEngineConfig();

  VehicleEngineConfig normalized() {
    final safeColdTemp = coldTempThresholdC.clamp(60.0, 85.0);
    final safeColdRpm = coldRpmLimit.clamp(3500.0, 6000.0);
    final safeVvt = vvtActivationRpm.clamp(4500.0, 6000.0);
    final safeRedline = redlineRpm.clamp(6200.0, 7800.0);
    final maxShift = (safeRedline - 250.0).clamp(5500.0, 7400.0);
    final safeShift = shiftLightRpm.clamp(5500.0, maxShift);
    final safeTank = fuelTankCapacityLiters.clamp(20.0, 120.0);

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
      fuelTankCapacityLiters: safeTank,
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
    double? fuelTankCapacityLiters,
  }) {
    return VehicleEngineConfig(
      vehicleName: vehicleName ?? this.vehicleName,
      plateOrVin: plateOrVin ?? this.plateOrVin,
      coldTempThresholdC: coldTempThresholdC ?? this.coldTempThresholdC,
      coldRpmLimit: coldRpmLimit ?? this.coldRpmLimit,
      vvtActivationRpm: vvtActivationRpm ?? this.vvtActivationRpm,
      shiftLightRpm: shiftLightRpm ?? this.shiftLightRpm,
      redlineRpm: redlineRpm ?? this.redlineRpm,
      fuelTankCapacityLiters:
          fuelTankCapacityLiters ?? this.fuelTankCapacityLiters,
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
        'fuelTankCapacityLiters': fuelTankCapacityLiters,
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
      fuelTankCapacityLiters:
          (json['fuelTankCapacityLiters'] as num?)?.toDouble() ?? 50.0,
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
        other.redlineRpm == redlineRpm &&
        other.fuelTankCapacityLiters == fuelTankCapacityLiters;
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
        fuelTankCapacityLiters,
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
  final double? tripDistanceKm;
  final double liters;
  final double? totalCostMxn;
  final bool fullTank;
  final String fuelGrade;
  final String station;
  final String notes;

  const FuelLogEntry({
    required this.id,
    required this.date,
    this.odometerKm = 0.0,
    this.tripDistanceKm,
    required this.liters,
    this.totalCostMxn,
    this.fullTank = true,
    this.fuelGrade = '',
    this.station = '',
    this.notes = '',
  });

  double? get directKmPerLiter =>
      (tripDistanceKm != null && tripDistanceKm! > 0 && liters > 0)
          ? tripDistanceKm! / liters
          : null;

  double? get pricePerLiter =>
      (totalCostMxn != null && liters > 0) ? totalCostMxn! / liters : null;

  FuelLogEntry copyWith({
    String? id,
    DateTime? date,
    double? odometerKm,
    double? tripDistanceKm,
    double? liters,
    double? totalCostMxn,
    bool? fullTank,
    String? fuelGrade,
    String? station,
    String? notes,
  }) {
    return FuelLogEntry(
      id: id ?? this.id,
      date: date ?? this.date,
      odometerKm: odometerKm ?? this.odometerKm,
      tripDistanceKm: tripDistanceKm ?? this.tripDistanceKm,
      liters: liters ?? this.liters,
      totalCostMxn: totalCostMxn ?? this.totalCostMxn,
      fullTank: fullTank ?? this.fullTank,
      fuelGrade: fuelGrade ?? this.fuelGrade,
      station: station ?? this.station,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'date': date.toIso8601String(),
        'odometerKm': odometerKm,
        'tripDistanceKm': tripDistanceKm,
        'liters': liters,
        'totalCostMxn': totalCostMxn,
        'fullTank': fullTank,
        'fuelGrade': fuelGrade,
        'station': station,
        'notes': notes,
      };

  factory FuelLogEntry.fromJson(Map<String, dynamic> json) {
    return FuelLogEntry(
      id: json['id'] as String? ?? '',
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      odometerKm: (json['odometerKm'] as num?)?.toDouble() ?? 0.0,
      tripDistanceKm: (json['tripDistanceKm'] as num?)?.toDouble(),
      liters: (json['liters'] as num?)?.toDouble() ?? 0.0,
      totalCostMxn: (json['totalCostMxn'] as num?)?.toDouble(),
      fullTank: json['fullTank'] as bool? ?? true,
      fuelGrade: json['fuelGrade'] as String? ?? '',
      station: json['station'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
    );
  }
}

/// Punto de tendencia histórica de rendimiento km/L y precio por litro.
class FuelTrendPoint {
  final DateTime date;
  final double kmPerLiter;
  final double odometerKm;
  final double? pricePerLiter;

  const FuelTrendPoint({
    required this.date,
    required this.kmPerLiter,
    required this.odometerKm,
    this.pricePerLiter,
  });
}

/// Resumen determinista del rendimiento de combustible, autonomía y gasto acumulado.
class FuelEfficiencySummary {
  final double? lastKmPerLiter;
  final double? averageKmPerLiter;
  final double? bestKmPerLiter;
  final double? worstKmPerLiter;
  final double totalLiters;
  final double totalDistanceLoggedKm;
  final double totalFuelSpentMxn;
  final double? costPerKmMxn;
  final double? averagePricePerLiter;
  final double? lastPricePerLiter;
  final double? estimatedFullTankRangeKm;
  final double? estimatedRemainingRangeKm;
  final double? estimatedFuelRemainingRatio;
  final double currentMonthSpentMxn;
  final double currentMonthLiters;
  final Map<String, double> perEntryKmPerLiter;
  final List<FuelTrendPoint> trendPoints;

  const FuelEfficiencySummary({
    this.lastKmPerLiter,
    this.averageKmPerLiter,
    this.bestKmPerLiter,
    this.worstKmPerLiter,
    this.totalLiters = 0.0,
    this.totalDistanceLoggedKm = 0.0,
    this.totalFuelSpentMxn = 0.0,
    this.costPerKmMxn,
    this.averagePricePerLiter,
    this.lastPricePerLiter,
    this.estimatedFullTankRangeKm,
    this.estimatedRemainingRangeKm,
    this.estimatedFuelRemainingRatio,
    this.currentMonthSpentMxn = 0.0,
    this.currentMonthLiters = 0.0,
    this.perEntryKmPerLiter = const <String, double>{},
    this.trendPoints = const <FuelTrendPoint>[],
  });

  factory FuelEfficiencySummary.fromLogs(
    List<FuelLogEntry> logs, {
    double tankCapacityLiters = 50.0,
    double? currentOdometerKm,
    DateTime? now,
  }) {
    if (logs.isEmpty) {
      return const FuelEfficiencySummary();
    }

    final refNow = now ?? DateTime.now();
    final safeTank = tankCapacityLiters.clamp(20.0, 120.0);
    final hasManualTrips =
        logs.any((e) => e.tripDistanceKm != null && e.tripDistanceKm! > 0);

    final asc = List<FuelLogEntry>.from(logs)
      ..sort((a, b) {
        if (hasManualTrips) {
          final dateCmp = a.date.compareTo(b.date);
          if (dateCmp != 0) return dateCmp;
          return a.odometerKm.compareTo(b.odometerKm);
        }
        final odoCmp = a.odometerKm.compareTo(b.odometerKm);
        if (odoCmp != 0) return odoCmp;
        return a.date.compareTo(b.date);
      });

    var totalLiters = 0.0;
    var totalSpent = 0.0;
    var currentMonthSpent = 0.0;
    var currentMonthLiters = 0.0;
    var pricedLiters = 0.0;
    var pricedSpent = 0.0;
    double? lastPricePerLiter;

    for (final entry in asc) {
      totalLiters += entry.liters;
      final cost = entry.totalCostMxn ?? 0.0;
      totalSpent += cost;
      if (entry.date.year == refNow.year && entry.date.month == refNow.month) {
        currentMonthLiters += entry.liters;
        currentMonthSpent += cost;
      }
      if (entry.totalCostMxn != null &&
          entry.totalCostMxn! > 0 &&
          entry.liters > 0) {
        pricedLiters += entry.liters;
        pricedSpent += entry.totalCostMxn!;
        lastPricePerLiter = entry.totalCostMxn! / entry.liters;
      }
    }

    final perEntry = <String, double>{};
    final trendPoints = <FuelTrendPoint>[];
    double? lastKml;
    double? bestKml;
    double? worstKml;
    var sumDeltaKm = 0.0;
    var sumLitersForAvg = 0.0;
    var sumCostForAvg = 0.0;

    FuelLogEntry? anchorFull;
    var pendingLiters = 0.0;
    var pendingCost = 0.0;

    for (final curr in asc) {
      if (curr.tripDistanceKm != null &&
          curr.tripDistanceKm! > 0 &&
          curr.liters > 0) {
        final deltaKm = curr.tripDistanceKm!;
        final kml = deltaKm / curr.liters;
        perEntry[curr.id] = kml;
        lastKml = kml;
        if (bestKml == null || kml > bestKml) bestKml = kml;
        if (worstKml == null || kml < worstKml) worstKml = kml;
        trendPoints.add(
          FuelTrendPoint(
            date: curr.date,
            kmPerLiter: kml,
            odometerKm: curr.odometerKm > 0 ? curr.odometerKm : deltaKm,
            pricePerLiter: curr.pricePerLiter,
          ),
        );
        sumDeltaKm += deltaKm;
        sumLitersForAvg += curr.liters;
        sumCostForAvg += curr.totalCostMxn ?? 0.0;
        pendingLiters = 0.0;
        pendingCost = 0.0;
        continue;
      }

      if (anchorFull == null) {
        if (curr.fullTank) {
          anchorFull = curr;
        }
        continue;
      }

      if (curr.liters > 0) {
        pendingLiters += curr.liters;
        pendingCost += curr.totalCostMxn ?? 0.0;
      }

      if (curr.fullTank) {
        final deltaKm = curr.odometerKm - anchorFull.odometerKm;
        if (deltaKm > 0 && pendingLiters > 0) {
          final kml = deltaKm / pendingLiters;
          perEntry[curr.id] = kml;
          lastKml = kml;
          if (bestKml == null || kml > bestKml) bestKml = kml;
          if (worstKml == null || kml < worstKml) worstKml = kml;
          trendPoints.add(
            FuelTrendPoint(
              date: curr.date,
              kmPerLiter: kml,
              odometerKm: curr.odometerKm,
              pricePerLiter: curr.pricePerLiter,
            ),
          );
          sumDeltaKm += deltaKm;
          sumLitersForAvg += pendingLiters;
          sumCostForAvg += pendingCost;
        }
        anchorFull = curr;
        pendingLiters = 0.0;
        pendingCost = 0.0;
      }
    }

    final avgKml = sumLitersForAvg > 0 ? sumDeltaKm / sumLitersForAvg : null;
    final costPerKm =
        sumDeltaKm > 0 && sumCostForAvg > 0 ? sumCostForAvg / sumDeltaKm : null;
    final avgPricePerLiter =
        pricedLiters > 0 ? pricedSpent / pricedLiters : null;

    final refKml = avgKml ?? lastKml;
    final fullTankRangeKm = refKml != null ? refKml * safeTank : null;
    double? remainingRangeKm;
    double? remainingRatio;

    if (refKml != null &&
        currentOdometerKm != null &&
        anchorFull != null &&
        anchorFull.odometerKm > 0 &&
        currentOdometerKm >= anchorFull.odometerKm) {
      final drivenSinceLastFull = (currentOdometerKm - anchorFull.odometerKm)
          .clamp(0.0, double.infinity);
      final litersConsumed = drivenSinceLastFull / refKml;
      final litersLeft =
          (safeTank + pendingLiters - litersConsumed).clamp(0.0, safeTank);
      remainingRatio = (litersLeft / safeTank).clamp(0.0, 1.0);
      remainingRangeKm = litersLeft * refKml;
    }

    return FuelEfficiencySummary(
      lastKmPerLiter: lastKml,
      averageKmPerLiter: avgKml,
      bestKmPerLiter: bestKml,
      worstKmPerLiter: worstKml,
      totalLiters: totalLiters,
      totalDistanceLoggedKm: sumDeltaKm,
      totalFuelSpentMxn: totalSpent,
      costPerKmMxn: costPerKm,
      averagePricePerLiter: avgPricePerLiter,
      lastPricePerLiter: lastPricePerLiter,
      estimatedFullTankRangeKm: fullTankRangeKm,
      estimatedRemainingRangeKm: remainingRangeKm,
      estimatedFuelRemainingRatio: remainingRatio,
      currentMonthSpentMxn: currentMonthSpent,
      currentMonthLiters: currentMonthLiters,
      perEntryKmPerLiter: perEntry,
      trendPoints: trendPoints,
    );
  }
}
