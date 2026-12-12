import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../cloud_sync_fcm/fcm_notification_service.dart';
import '../models/vehicle_garage_models.dart';

/// Estado completo del módulo **GARAGE** (configuración F4R, bitácora y combustible).
class VehicleGarageState {
  final VehicleEngineConfig engineConfig;
  final List<MaintenanceLogEntry> maintenanceLogs;
  final List<FuelLogEntry> fuelLogs;

  const VehicleGarageState({
    this.engineConfig = VehicleEngineConfig.oemF4r736,
    this.maintenanceLogs = const <MaintenanceLogEntry>[],
    this.fuelLogs = const <FuelLogEntry>[],
  });

  FuelEfficiencySummary get fuelSummary => FuelEfficiencySummary.fromLogs(
        fuelLogs,
        tankCapacityLiters: engineConfig.fuelTankCapacityLiters,
      );

  FuelEfficiencySummary fuelSummaryForOdometer(double currentOdometerKm) =>
      FuelEfficiencySummary.fromLogs(
        fuelLogs,
        tankCapacityLiters: engineConfig.fuelTankCapacityLiters,
        currentOdometerKm: currentOdometerKm,
      );

  VehicleGarageState copyWith({
    VehicleEngineConfig? engineConfig,
    List<MaintenanceLogEntry>? maintenanceLogs,
    List<FuelLogEntry>? fuelLogs,
  }) {
    return VehicleGarageState(
      engineConfig: engineConfig ?? this.engineConfig,
      maintenanceLogs: maintenanceLogs ?? this.maintenanceLogs,
      fuelLogs: fuelLogs ?? this.fuelLogs,
    );
  }
}

/// Controlador de **GARAGE** con persistencia local en `SharedPreferences`.
class VehicleGarageNotifier extends Notifier<VehicleGarageState> {
  static const String _prefEngineConfigKey = 'rs_vehicle_engine_config_v1';
  static const String _prefMaintenanceLogsKey =
      'rs_vehicle_maintenance_logs_v1';
  static const String _prefFuelLogsKey = 'rs_vehicle_fuel_logs_v1';

  @override
  VehicleGarageState build() {
    _loadSavedGarageData();
    return const VehicleGarageState();
  }

  Future<void> _loadSavedGarageData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      var loadedConfig = VehicleEngineConfig.oemF4r736;
      final configRaw = prefs.getString(_prefEngineConfigKey);
      if (configRaw != null && configRaw.isNotEmpty) {
        final decoded = jsonDecode(configRaw);
        if (decoded is Map<String, dynamic>) {
          loadedConfig = VehicleEngineConfig.fromJson(decoded);
        }
      }

      final maintenanceRaw = prefs.getStringList(_prefMaintenanceLogsKey);
      final loadedMaintenance = <MaintenanceLogEntry>[];
      if (maintenanceRaw != null) {
        for (final item in maintenanceRaw) {
          final decoded = jsonDecode(item);
          if (decoded is Map<String, dynamic>) {
            loadedMaintenance.add(MaintenanceLogEntry.fromJson(decoded));
          }
        }
        loadedMaintenance.sort((a, b) => b.date.compareTo(a.date));
      }

      final fuelRaw = prefs.getStringList(_prefFuelLogsKey);
      final loadedFuel = <FuelLogEntry>[];
      if (fuelRaw != null) {
        for (final item in fuelRaw) {
          final decoded = jsonDecode(item);
          if (decoded is Map<String, dynamic>) {
            loadedFuel.add(FuelLogEntry.fromJson(decoded));
          }
        }
        loadedFuel.sort((a, b) => b.date.compareTo(a.date));
      }

      state = VehicleGarageState(
        engineConfig: loadedConfig,
        maintenanceLogs: loadedMaintenance,
        fuelLogs: loadedFuel,
      );
    } catch (_) {}
  }

  Future<void> updateEngineConfig(VehicleEngineConfig next) async {
    final normalized = next.normalized();
    state = state.copyWith(engineConfig: normalized);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefEngineConfigKey,
        jsonEncode(normalized.toJson()),
      );
    } catch (_) {}
  }

  Future<void> resetEngineConfigToOem() =>
      updateEngineConfig(VehicleEngineConfig.oemF4r736);

  Future<void> addMaintenanceLog(
    MaintenanceLogEntry entry, {
    bool syncServiceTracker = true,
  }) async {
    final updated = <MaintenanceLogEntry>[
      entry,
      ...state.maintenanceLogs.where((e) => e.id != entry.id),
    ]..sort((a, b) => b.date.compareTo(a.date));

    state = state.copyWith(maintenanceLogs: updated);
    await _persistMaintenanceLogs(updated);

    final fcmNotifier = ref.read(fcmTopicsProvider.notifier);
    final currentOdo = ref.read(fcmTopicsProvider).vehicleOdometerKm;
    if (entry.odometerKm > 0 && entry.odometerKm > currentOdo) {
      await fcmNotifier.updateVehicleOdometerKm(entry.odometerKm);
    }
    if (syncServiceTracker && entry.category.syncsWithServiceTracker) {
      await fcmNotifier.markServiceCompletedAtKm(
        entry.category.syncKey,
        entry.odometerKm,
      );
    }
  }

  Future<void> deleteMaintenanceLog(String id) async {
    final updated =
        state.maintenanceLogs.where((entry) => entry.id != id).toList();
    state = state.copyWith(maintenanceLogs: updated);
    await _persistMaintenanceLogs(updated);
  }

  Future<void> addFuelLog(FuelLogEntry entry) async {
    final updated = <FuelLogEntry>[
      entry,
      ...state.fuelLogs.where((e) => e.id != entry.id),
    ]..sort((a, b) => b.date.compareTo(a.date));

    state = state.copyWith(fuelLogs: updated);
    await _persistFuelLogs(updated);

    final fcmNotifier = ref.read(fcmTopicsProvider.notifier);
    final currentOdo = ref.read(fcmTopicsProvider).vehicleOdometerKm;
    if (entry.odometerKm > 0 && entry.odometerKm > currentOdo) {
      await fcmNotifier.updateVehicleOdometerKm(entry.odometerKm);
    }
  }

  Future<void> deleteFuelLog(String id) async {
    final updated = state.fuelLogs.where((entry) => entry.id != id).toList();
    state = state.copyWith(fuelLogs: updated);
    await _persistFuelLogs(updated);
  }

  Future<void> _persistMaintenanceLogs(List<MaintenanceLogEntry> logs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefMaintenanceLogsKey,
        logs.map((e) => jsonEncode(e.toJson())).toList(),
      );
    } catch (_) {}
  }

  Future<void> _persistFuelLogs(List<FuelLogEntry> logs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefFuelLogsKey,
        logs.map((e) => jsonEncode(e.toJson())).toList(),
      );
    } catch (_) {}
  }
}

final vehicleGarageProvider =
    NotifierProvider<VehicleGarageNotifier, VehicleGarageState>(
  VehicleGarageNotifier.new,
);
