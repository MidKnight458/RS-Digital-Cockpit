import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth_profile/screens/pilot_profile_screen.dart';
import '../../cloud_sync_fcm/fcm_notification_service.dart';
import '../../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../models/vehicle_garage_models.dart';
import '../providers/vehicle_garage_providers.dart';

/// Apartado **GARAGE (Mi Vehículo)**:
/// 1) Identidad del vehículo y acceso rápido a los ajustes de Vehículo y Motor.
/// 2) Odómetro automático (OBD2 + GPS) e intervalos de servicio programados.
/// 3) Bitácora de mantenimiento y registro de combustible con rendimiento km/L.
class VehicleGarageScreen extends ConsumerWidget {
  const VehicleGarageScreen({super.key});

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  Future<void> _openEditVehicleIdentityDialog(
    BuildContext context,
    VehicleGarageNotifier notifier,
    VehicleEngineConfig current,
  ) async {
    final updated = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _VehicleIdentityDialog(
        initialName: current.vehicleName,
        initialPlateOrVin: current.plateOrVin,
      ),
    );
    if (updated != null) {
      await notifier.updateEngineConfig(
        current.copyWith(vehicleName: updated.$1, plateOrVin: updated.$2),
      );
    }
  }

  Future<void> _openAddMaintenanceDialog(
    BuildContext context,
    VehicleGarageNotifier notifier,
    double currentOdoKm,
  ) async {
    final result = await showDialog<(MaintenanceLogEntry, bool)>(
      context: context,
      builder: (_) => _AddMaintenanceDialog(initialOdometerKm: currentOdoKm),
    );
    if (result != null) {
      await notifier.addMaintenanceLog(
        result.$1,
        syncServiceTracker: result.$2,
      );
    }
  }

  Future<void> _openAddFuelDialog(
    BuildContext context,
    VehicleGarageNotifier notifier,
    double currentOdoKm, {
    FuelLogEntry? existing,
    double? suggestedPricePerLiter,
  }) async {
    final result = await showDialog<FuelLogEntry>(
      context: context,
      builder: (_) => _AddFuelDialog(
        initialOdometerKm: currentOdoKm,
        existing: existing,
        suggestedPricePerLiter: suggestedPricePerLiter,
      ),
    );
    if (result != null) {
      await notifier.addFuelLog(result);
    }
  }

  Future<void> _openEditTankCapacityDialog(
    BuildContext context,
    VehicleGarageNotifier notifier,
    VehicleEngineConfig current,
  ) async {
    final updated = await showDialog<double>(
      context: context,
      builder: (_) => _TankCapacityDialog(
        initialCapacityLiters: current.fuelTankCapacityLiters,
      ),
    );
    if (updated != null) {
      await notifier.updateEngineConfig(
        current.copyWith(fuelTankCapacityLiters: updated),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final garageState = ref.watch(vehicleGarageProvider);
    final garageNotifier = ref.read(vehicleGarageProvider.notifier);
    final currentOdoKm = ref.watch(
      fcmTopicsProvider.select((s) => s.vehicleOdometerKm),
    );
    final config = garageState.engineConfig;
    final fuelSummary = garageState.fuelSummaryForOdometer(currentOdoKm);
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final accentGold = RenaultSportPalette.accentGold(context);
    final accentCyan = RenaultSportPalette.accentCyan(context);
    final insetBg = RenaultSportPalette.cardInsetBg(context);
    final insetBorder = RenaultSportPalette.cardInsetBorder(context);
    final subtleText = RenaultSportPalette.subtleText(context);
    final suggestedPrice =
        fuelSummary.lastPricePerLiter ?? fuelSummary.averagePricePerLiter;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Cabecera del vehículo
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.garage_rounded, color: primary, size: 28),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  config.vehicleName.toUpperCase(),
                                  style: AppTheme.renaultSportHeaderStyle(
                                    fontSize: 16,
                                    color: primary,
                                  ),
                                ),
                                Text(
                                  '${config.plateOrVin} • ${currentOdoKm.toStringAsFixed(1)} km',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => ref
                                .read(cockpitTabProvider.notifier)
                                .openSettingsCategory(
                                  SettingsCategory.vehicleEngine,
                                ),
                            icon: const Icon(Icons.tune_rounded, size: 16),
                            label: Text(
                              l10n.pick('AJUSTES MOTOR', 'ENGINE SETTINGS'),
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: () => _openEditVehicleIdentityDialog(
                              context,
                              garageNotifier,
                              config,
                            ),
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            label: Text(
                              l10n.pick('EDITAR VEHÍCULO', 'EDIT VEHICLE'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 2. Odómetro Automático e Intervalos de Servicio Programados
              const OdometerMaintenanceCard(),

              const SizedBox(height: 12),

              // 3. Bitácora de Mantenimiento + Registro de Combustible (2 columnas en horizontal)
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 820;

                  final maintenanceCard = Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                l10n.pick(
                                  'BITÁCORA DE MANTENIMIENTO (${garageState.maintenanceLogs.length})',
                                  'MAINTENANCE LOG (${garageState.maintenanceLogs.length})',
                                ),
                                style: AppTheme.renaultSportHeaderStyle(
                                  fontSize: 15,
                                  color: primary,
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: () => _openAddMaintenanceDialog(
                                  context,
                                  garageNotifier,
                                  currentOdoKm,
                                ),
                                icon: const Icon(Icons.add_rounded, size: 17),
                                label: Text(
                                  l10n.pick('AGREGAR SERVICIO', 'ADD SERVICE'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (garageState.maintenanceLogs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  l10n.pick(
                                    'Sin servicios registrados aún. Registra cambios de aceite, bujías, distribución o frenos.',
                                    'No maintenance records yet. Log oil changes, spark plugs, timing belt or brakes.',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            )
                          else
                            Column(
                              children:
                                  garageState.maintenanceLogs.map((entry) {
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        primary.withValues(alpha: 0.16),
                                    child: Icon(
                                      entry.category.icon,
                                      size: 19,
                                      color: primary,
                                    ),
                                  ),
                                  title: Text(
                                    entry.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${_formatDate(entry.date)} • ${entry.odometerKm.toStringAsFixed(0)} km'
                                    '${entry.costMxn != null ? ' • \$${entry.costMxn!.toStringAsFixed(0)}' : ''}'
                                    '${entry.notes.isNotEmpty ? '\n${entry.notes}' : ''}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: IconButton(
                                    tooltip: l10n.pick(
                                      'Eliminar registro',
                                      'Delete entry',
                                    ),
                                    onPressed: () => garageNotifier
                                        .deleteMaintenanceLog(entry.id),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 19,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    ),
                  );

                  final fuelCard = Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                l10n.pick(
                                  'COMBUSTIBLE Y RENDIMIENTO',
                                  'FUEL & EFFICIENCY',
                                ),
                                style: AppTheme.renaultSportHeaderStyle(
                                  fontSize: 15,
                                  color: shiftGreen,
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: () => _openAddFuelDialog(
                                  context,
                                  garageNotifier,
                                  currentOdoKm,
                                  suggestedPricePerLiter: suggestedPrice,
                                ),
                                icon: const Icon(
                                  Icons.local_gas_station_rounded,
                                  size: 17,
                                ),
                                label: Text(
                                  l10n.pick('REGISTRAR CARGA', 'ADD FILL-UP'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Barra de autonomía estimada y capacidad configurable del tanque
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: insetBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: insetBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.local_gas_station_rounded,
                                      size: 16,
                                      color: shiftGreen,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        l10n.pick(
                                          'AUTONOMÍA ESTIMADA',
                                          'ESTIMATED RANGE',
                                        ),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: subtleText,
                                          letterSpacing: 0.7,
                                        ),
                                      ),
                                    ),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () => _openEditTankCapacityDialog(
                                        context,
                                        garageNotifier,
                                        config,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              primary.withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color:
                                                primary.withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '${config.fuelTankCapacityLiters.toStringAsFixed(0)} L',
                                              style: AppTheme
                                                  .telemetryNumericStyle(
                                                fontSize: 11,
                                                color: primary,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Icon(
                                              Icons.edit_rounded,
                                              size: 12,
                                              color: primary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                if (fuelSummary.estimatedRemainingRangeKm !=
                                    null) ...[
                                  Builder(
                                    builder: (context) {
                                      final ratio = fuelSummary
                                              .estimatedFuelRemainingRatio ??
                                          1.0;
                                      final barColor = ratio < 0.2
                                          ? Theme.of(context).colorScheme.error
                                          : (ratio < 0.4
                                              ? accentGold
                                              : shiftGreen);
                                      final pct = (ratio * 100).round();
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.baseline,
                                            textBaseline:
                                                TextBaseline.alphabetic,
                                            children: [
                                              Text(
                                                '~${fuelSummary.estimatedRemainingRangeKm!.toStringAsFixed(0)} km',
                                                style: AppTheme
                                                    .digitalDisplayStyle(
                                                  fontSize: 22,
                                                  color: barColor,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  '/ ${fuelSummary.estimatedFullTankRangeKm!.toStringAsFixed(0)} km (${l10n.pick('tanque', 'tank')} $pct%)',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: subtleText,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(5),
                                            child: LinearProgressIndicator(
                                              value: ratio,
                                              minHeight: 7,
                                              backgroundColor: barColor
                                                  .withValues(alpha: 0.14),
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                barColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ] else if (fuelSummary
                                        .estimatedFullTankRangeKm !=
                                    null)
                                  Text(
                                    '~${fuelSummary.estimatedFullTankRangeKm!.toStringAsFixed(0)} km ${l10n.pick('por tanque lleno', 'per full tank')} (${config.fuelTankCapacityLiters.toStringAsFixed(0)} L)',
                                    style: AppTheme.telemetryNumericStyle(
                                      fontSize: 13,
                                      color: shiftGreen,
                                    ),
                                  )
                                else
                                  Text(
                                    l10n.pick(
                                      'Registra 2 cargas llenas para calcular autonomía estimada del tanque.',
                                      'Log 2 full-tank fill-ups to estimate remaining tank range.',
                                    ),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: subtleText,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              _GarageStatChip(
                                label: l10n.pick('ÚLTIMO', 'LAST'),
                                value: fuelSummary.lastKmPerLiter != null
                                    ? '${fuelSummary.lastKmPerLiter!.toStringAsFixed(1)} km/L • ${(100.0 / fuelSummary.lastKmPerLiter!).toStringAsFixed(1)} L/100'
                                    : '--',
                                color: shiftGreen,
                              ),
                              _GarageStatChip(
                                label: l10n.pick('PROMEDIO', 'AVERAGE'),
                                value: fuelSummary.averageKmPerLiter != null
                                    ? '${fuelSummary.averageKmPerLiter!.toStringAsFixed(1)} km/L'
                                    : '--',
                                color: primary,
                              ),
                              if (fuelSummary.bestKmPerLiter != null)
                                _GarageStatChip(
                                  label: l10n.pick('MEJOR', 'BEST'),
                                  value:
                                      '${fuelSummary.bestKmPerLiter!.toStringAsFixed(1)} km/L',
                                  color: shiftGreen,
                                ),
                              _GarageStatChip(
                                label: l10n.pick('COSTO / KM', 'COST / KM'),
                                value: fuelSummary.costPerKmMxn != null
                                    ? '\$${fuelSummary.costPerKmMxn!.toStringAsFixed(2)}/km'
                                    : '--',
                                color: accentGold,
                              ),
                              _GarageStatChip(
                                label: l10n.pick('PRECIO / L', 'PRICE / L'),
                                value: suggestedPrice != null
                                    ? '\$${suggestedPrice.toStringAsFixed(2)}/L'
                                    : '--',
                                color: accentCyan,
                              ),
                              _GarageStatChip(
                                label: l10n.pick('ESTE MES', 'THIS MONTH'),
                                value:
                                    '\$${fuelSummary.currentMonthSpentMxn.toStringAsFixed(0)} (${fuelSummary.currentMonthLiters.toStringAsFixed(0)}L)',
                                color: primary,
                              ),
                              _GarageStatChip(
                                label: l10n.pick('LITROS', 'LITERS'),
                                value:
                                    '${fuelSummary.totalLiters.toStringAsFixed(1)} L',
                                color: accentGold,
                              ),
                              if (fuelSummary.totalDistanceLoggedKm > 0)
                                _GarageStatChip(
                                  label: l10n.pick('KM REC.', 'KM DRIVEN'),
                                  value:
                                      '${fuelSummary.totalDistanceLoggedKm.toStringAsFixed(0)} km',
                                  color: shiftGreen,
                                ),
                              _GarageStatChip(
                                label: l10n.pick('GASTO TOTAL', 'TOTAL COST'),
                                value:
                                    '\$${fuelSummary.totalFuelSpentMxn.toStringAsFixed(0)}',
                                color: accentCyan,
                              ),
                            ],
                          ),
                          if (fuelSummary.trendPoints.length >= 2) ...[
                            const SizedBox(height: 12),
                            _FuelTrendChart(
                              points: fuelSummary.trendPoints,
                              averageKmPerLiter: fuelSummary.averageKmPerLiter,
                              lineColor: shiftGreen,
                              averageColor: accentGold,
                              bgColor: insetBg,
                              borderColor: insetBorder,
                              subtleTextColor: subtleText,
                              title: l10n.pick(
                                'TENDENCIA DE RENDIMIENTO (KM/L)',
                                'EFFICIENCY TREND (KM/L)',
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          if (garageState.fuelLogs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  l10n.pick(
                                    'Registra tus km recorridos y litros repostados para calcular al instante tu rendimiento en km/L, L/100km y costo por kilómetro sin depender de OBD2.',
                                    'Log your trip km driven and liters refueled to instantly calculate km/L, L/100km and cost per km without relying on OBD2.',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            )
                          else
                            Column(
                              children: garageState.fuelLogs.map((entry) {
                                final kml =
                                    fuelSummary.perEntryKmPerLiter[entry.id];
                                final pricePerL = entry.pricePerLiter;
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        shiftGreen.withValues(alpha: 0.16),
                                    child: Icon(
                                      Icons.local_gas_station_rounded,
                                      size: 19,
                                      color: shiftGreen,
                                    ),
                                  ),
                                  title: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        entry.tripDistanceKm != null &&
                                                entry.tripDistanceKm! > 0
                                            ? '${entry.tripDistanceKm!.toStringAsFixed(1)} km • ${entry.liters.toStringAsFixed(2)} L'
                                                '${kml != null ? ' (${kml.toStringAsFixed(1)} km/L)' : ''}'
                                            : '${entry.liters.toStringAsFixed(2)} L • ${entry.odometerKm.toStringAsFixed(0)} km'
                                                '${kml != null ? ' (${kml.toStringAsFixed(1)} km/L)' : ''}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      if (entry.fuelGrade.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                primary.withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: primary.withValues(
                                                alpha: 0.35,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            '${entry.fuelGrade} OCT',
                                            style:
                                                AppTheme.telemetryNumericStyle(
                                              fontSize: 9.5,
                                              color: primary,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    '${_formatDate(entry.date)}'
                                    '${entry.totalCostMxn != null ? ' • \$${entry.totalCostMxn!.toStringAsFixed(0)}' : ''}'
                                    '${pricePerL != null ? ' (\$${pricePerL.toStringAsFixed(2)}/L)' : ''}'
                                    '${(entry.tripDistanceKm == null || entry.tripDistanceKm! <= 0) ? (entry.fullTank ? ' • ${l10n.pick('Tanque lleno', 'Full tank')}' : ' • ${l10n.pick('Carga parcial', 'Partial fill')}') : ''}'
                                    '${kml != null ? ' • ${(100.0 / kml).toStringAsFixed(1)} L/100' : ''}'
                                    '${entry.station.isNotEmpty ? ' • ${entry.station}' : ''}'
                                    '${entry.notes.isNotEmpty ? '\n${entry.notes}' : ''}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: l10n.pick(
                                          'Editar carga',
                                          'Edit fill-up',
                                        ),
                                        onPressed: () => _openAddFuelDialog(
                                          context,
                                          garageNotifier,
                                          currentOdoKm,
                                          existing: entry,
                                          suggestedPricePerLiter:
                                              suggestedPrice,
                                        ),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 19,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: l10n.pick(
                                          'Eliminar carga',
                                          'Delete fill-up',
                                        ),
                                        onPressed: () async {
                                          await garageNotifier
                                              .deleteFuelLog(entry.id);
                                          if (!context.mounted) return;
                                          final messenger =
                                              ScaffoldMessenger.of(context);
                                          messenger.clearSnackBars();
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                l10n.pick(
                                                  'Carga eliminada (${entry.liters.toStringAsFixed(1)} L)',
                                                  'Fill-up deleted (${entry.liters.toStringAsFixed(1)} L)',
                                                ),
                                              ),
                                              action: SnackBarAction(
                                                label: l10n.pick(
                                                  'DESHACER',
                                                  'UNDO',
                                                ),
                                                onPressed: () {
                                                  garageNotifier
                                                      .addFuelLog(entry);
                                                },
                                              ),
                                            ),
                                          );
                                        },
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 19,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    ),
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: maintenanceCard),
                        const SizedBox(width: 12),
                        Expanded(child: fuelCard),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      maintenanceCard,
                      const SizedBox(height: 12),
                      fuelCard,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GarageStatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _GarageStatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
          ),
          Text(
            value,
            style: AppTheme.telemetryNumericStyle(
              fontSize: 14,
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _VehicleIdentityDialog extends StatefulWidget {
  final String initialName;
  final String initialPlateOrVin;

  const _VehicleIdentityDialog({
    required this.initialName,
    required this.initialPlateOrVin,
  });

  @override
  State<_VehicleIdentityDialog> createState() => _VehicleIdentityDialogState();
}

class _VehicleIdentityDialogState extends State<_VehicleIdentityDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _plateController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _plateController = TextEditingController(text: widget.initialPlateOrVin);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _plateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.pick('Datos del Vehículo', 'Vehicle Details')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: l10n.pick('Modelo / Nombre', 'Model / Name'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _plateController,
              decoration: InputDecoration(
                labelText: l10n.pick(
                  'Motor / Placa / Serie',
                  'Engine / Plate / VIN',
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.pick('CANCELAR', 'CANCEL')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(
            (_nameController.text.trim(), _plateController.text.trim()),
          ),
          child: Text(l10n.pick('GUARDAR', 'SAVE')),
        ),
      ],
    );
  }
}

class _AddMaintenanceDialog extends StatefulWidget {
  final double initialOdometerKm;

  const _AddMaintenanceDialog({required this.initialOdometerKm});

  @override
  State<_AddMaintenanceDialog> createState() => _AddMaintenanceDialogState();
}

class _AddMaintenanceDialogState extends State<_AddMaintenanceDialog> {
  MaintenanceCategory _category = MaintenanceCategory.oil;
  bool _syncTracker = true;
  bool _initializedLocalizedTitle = false;
  late final TextEditingController _titleController;
  late final TextEditingController _odoController;
  late final TextEditingController _costController;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: _category.label);
    _odoController = TextEditingController(
      text: widget.initialOdometerKm.toStringAsFixed(0),
    );
    _costController = TextEditingController();
    _notesController = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedLocalizedTitle) {
      _initializedLocalizedTitle = true;
      _titleController.text = _category.localizedLabel(context.l10n);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _odoController.dispose();
    _costController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.pick('Registrar Mantenimiento', 'Log Maintenance')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<MaintenanceCategory>(
              initialValue: _category,
              decoration: InputDecoration(
                labelText: l10n.pick('Categoría', 'Category'),
              ),
              items: MaintenanceCategory.values
                  .map(
                    (c) => DropdownMenuItem<MaintenanceCategory>(
                      value: c,
                      child: Text(c.localizedLabel(l10n)),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val == null) return;
                setState(() {
                  _category = val;
                  _titleController.text = val.localizedLabel(l10n);
                });
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: l10n.pick('Descripción', 'Description'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _odoController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: l10n.pick('Kilometraje (km)', 'Odometer (km)'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _costController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: l10n.pick('Costo (opcional)', 'Cost (optional)'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: l10n.pick(
                  'Notas (marca, taller, observaciones)',
                  'Notes (parts, shop, details)',
                ),
              ),
            ),
            if (_category.syncsWithServiceTracker) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  l10n.pick(
                    'Reiniciar contador de alerta de servicio',
                    'Reset service interval reminder',
                  ),
                  style: const TextStyle(fontSize: 12.5),
                ),
                value: _syncTracker,
                onChanged: (v) => setState(() => _syncTracker = v),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.pick('CANCELAR', 'CANCEL')),
        ),
        ElevatedButton(
          onPressed: () {
            final odo = double.tryParse(_odoController.text.trim()) ??
                widget.initialOdometerKm;
            final cost = double.tryParse(_costController.text.trim());
            final title = _titleController.text.trim().isEmpty
                ? _category.localizedLabel(l10n)
                : _titleController.text.trim();
            final entry = MaintenanceLogEntry(
              id: 'MNT-${DateTime.now().millisecondsSinceEpoch}',
              category: _category,
              title: title,
              odometerKm: odo,
              date: DateTime.now(),
              notes: _notesController.text.trim(),
              costMxn: cost,
            );
            Navigator.of(context).pop((entry, _syncTracker));
          },
          child: Text(l10n.pick('GUARDAR', 'SAVE')),
        ),
      ],
    );
  }
}

class _AddFuelDialog extends StatefulWidget {
  final double initialOdometerKm;
  final FuelLogEntry? existing;
  final double? suggestedPricePerLiter;

  const _AddFuelDialog({
    required this.initialOdometerKm,
    this.existing,
    this.suggestedPricePerLiter,
  });

  @override
  State<_AddFuelDialog> createState() => _AddFuelDialogState();
}

class _AddFuelDialogState extends State<_AddFuelDialog> {
  static const List<String> _fuelGrades = <String>[
    '87',
    '91',
    '93',
    '98',
    'E85',
  ];

  late DateTime _selectedDate;
  late String _selectedGrade;
  late final TextEditingController _distanceController;
  late final TextEditingController _litersController;
  late final TextEditingController _pricePerLiterController;
  late final TextEditingController _costController;
  late final TextEditingController _stationController;
  late final TextEditingController _notesController;
  bool _isAutoUpdating = false;
  String? _lastManualField;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _selectedDate = existing?.date ?? DateTime.now();
    _selectedGrade = existing?.fuelGrade ?? '';

    _distanceController = TextEditingController(
      text: existing?.tripDistanceKm != null && existing!.tripDistanceKm! > 0
          ? existing.tripDistanceKm!.toStringAsFixed(1)
          : '',
    );
    _litersController = TextEditingController(
      text: existing != null ? existing.liters.toStringAsFixed(2) : '',
    );
    final initialPrice =
        existing?.pricePerLiter ?? widget.suggestedPricePerLiter;
    _pricePerLiterController = TextEditingController(
      text: initialPrice != null ? initialPrice.toStringAsFixed(2) : '',
    );
    _costController = TextEditingController(
      text: existing?.totalCostMxn != null
          ? existing!.totalCostMxn!.toStringAsFixed(2)
          : '',
    );
    _stationController = TextEditingController(text: existing?.station ?? '');
    _notesController = TextEditingController(text: existing?.notes ?? '');
  }

  @override
  void dispose() {
    _distanceController.dispose();
    _litersController.dispose();
    _pricePerLiterController.dispose();
    _costController.dispose();
    _stationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double? _parseNum(TextEditingController ctrl) {
    final normalized = ctrl.text.trim().replaceAll(',', '.');
    return double.tryParse(normalized);
  }

  void _onLitersChanged(String _) {
    if (_isAutoUpdating) return;
    _lastManualField = 'liters';
    final liters = _parseNum(_litersController);
    if (liters == null || liters <= 0) {
      setState(() => _validationError = null);
      return;
    }
    final price = _parseNum(_pricePerLiterController);
    final cost = _parseNum(_costController);

    _isAutoUpdating = true;
    try {
      if (price != null && price > 0) {
        _costController.text = (liters * price).toStringAsFixed(2);
      } else if (cost != null && cost > 0) {
        _pricePerLiterController.text = (cost / liters).toStringAsFixed(2);
      }
    } finally {
      _isAutoUpdating = false;
    }
    setState(() => _validationError = null);
  }

  void _onPriceChanged(String _) {
    if (_isAutoUpdating) return;
    _lastManualField = 'price';
    final price = _parseNum(_pricePerLiterController);
    if (price == null || price <= 0) {
      setState(() {});
      return;
    }
    final liters = _parseNum(_litersController);
    final cost = _parseNum(_costController);

    _isAutoUpdating = true;
    try {
      if (liters != null && liters > 0) {
        _costController.text = (liters * price).toStringAsFixed(2);
      } else if (cost != null && cost > 0) {
        _litersController.text = (cost / price).toStringAsFixed(2);
      }
    } finally {
      _isAutoUpdating = false;
    }
    setState(() {});
  }

  void _onCostChanged(String _) {
    if (_isAutoUpdating) return;
    final cost = _parseNum(_costController);
    if (cost == null || cost <= 0) {
      setState(() {});
      return;
    }
    final liters = _parseNum(_litersController);
    final price = _parseNum(_pricePerLiterController);

    _isAutoUpdating = true;
    try {
      if (liters != null &&
          liters > 0 &&
          (_lastManualField == 'liters' || price == null || price <= 0)) {
        _pricePerLiterController.text = (cost / liters).toStringAsFixed(2);
      } else if (price != null && price > 0) {
        _litersController.text = (cost / price).toStringAsFixed(2);
      }
    } finally {
      _isAutoUpdating = false;
    }
    _lastManualField = 'cost';
    setState(() {});
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isAfter(now) ? now : _selectedDate,
      firstDate: DateTime(2010),
      lastDate: now.add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedDate.hour,
          _selectedDate.minute,
        );
      });
    }
  }

  String _formatShortDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final retro = RsRetroPalette.maybeOf(context);
    final isEdit = widget.existing != null;

    final distanceVal = _parseNum(_distanceController);
    final litersVal = _parseNum(_litersController);
    final priceVal = _parseNum(_pricePerLiterController);
    var costVal = _parseNum(_costController);
    if (costVal == null &&
        litersVal != null &&
        litersVal > 0 &&
        priceVal != null &&
        priceVal > 0) {
      costVal = litersVal * priceVal;
    }
    final liveKml = (distanceVal != null &&
            distanceVal > 0 &&
            litersVal != null &&
            litersVal > 0)
        ? distanceVal / litersVal
        : null;
    final liveCostPerKm = (distanceVal != null &&
            distanceVal > 0 &&
            costVal != null &&
            costVal > 0)
        ? costVal / distanceVal
        : null;

    return AlertDialog(
      title: Text(
        isEdit
            ? l10n.pick('Editar Carga de Combustible', 'Edit Fuel Fill-Up')
            : l10n.pick('Registrar Carga de Combustible', 'Log Fuel Fill-Up'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _distanceController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() => _validationError = null),
                    decoration: InputDecoration(
                      labelText: l10n.pick('Km recorridos', 'Km driven'),
                      hintText: '420.0',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_rounded, size: 15),
                  label: Text(_formatShortDate(_selectedDate)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _litersController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: _onLitersChanged,
                    decoration: InputDecoration(
                      labelText: l10n.pick(
                        'Litros repostados (L)',
                        'Liters refueled (L)',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _pricePerLiterController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: _onPriceChanged,
                    decoration: InputDecoration(
                      labelText: l10n.pick('Precio / L (\$)', 'Price / L (\$)'),
                    ),
                  ),
                ),
              ],
            ),
            if (liveKml != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: retro != null
                      ? retro.panel
                      : shiftGreen.withValues(alpha: 0.14),
                  borderRadius: retro != null
                      ? BorderRadius.zero
                      : BorderRadius.circular(10),
                  border: Border.all(
                    color: retro != null ? retro.ink : shiftGreen,
                    width: 1.3,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.speed_rounded, size: 18, color: shiftGreen),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${liveKml.toStringAsFixed(1)} km/L  •  ${(100.0 / liveKml).toStringAsFixed(1)} L/100km'
                        '${liveCostPerKm != null ? '  •  \$${liveCostPerKm.toStringAsFixed(2)}/km' : ''}',
                        style: AppTheme.telemetryNumericStyle(
                          fontSize: 12.5,
                          color: retro != null ? retro.ink : shiftGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _costController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: _onCostChanged,
              decoration: InputDecoration(
                labelText: l10n.pick(
                  'Costo total (calculado o manual)',
                  'Total cost (auto or manual)',
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.pick('Octanaje / Tipo', 'Octane / Fuel Grade'),
              style:
                  const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _fuelGrades.map((grade) {
                final selected = _selectedGrade == grade;
                return ChoiceChip(
                  key: ValueKey<String>('fuel_grade_$grade'),
                  showCheckmark: false,
                  selected: selected,
                  selectedColor: retro != null
                      ? retro.inverseBg
                      : primary.withValues(alpha: 0.2),
                  side: retro != null
                      ? BorderSide(color: selected ? retro.ink : retro.line)
                      : null,
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (selected) ...[
                        Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: retro != null ? retro.inverseFg : primary,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        grade,
                        style: retro != null
                            ? TextStyle(
                                color: selected ? retro.inverseFg : retro.ink,
                              )
                            : null,
                      ),
                    ],
                  ),
                  onSelected: (v) {
                    setState(() => _selectedGrade = v ? grade : '');
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _stationController,
              decoration: InputDecoration(
                labelText: l10n.pick(
                  'Estación / Marca (opcional)',
                  'Gas Station / Brand (optional)',
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              decoration: InputDecoration(
                labelText: l10n.pick('Notas (opcional)', 'Notes (optional)'),
              ),
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 8),
              Text(
                _validationError!,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.pick('CANCELAR', 'CANCEL')),
        ),
        ElevatedButton(
          onPressed: () {
            final distance = _parseNum(_distanceController);
            final liters = _parseNum(_litersController);
            if (distance == null || distance <= 0) {
              setState(() {
                _validationError = l10n.pick(
                  'Ingresa los kilómetros recorridos (mayor a 0).',
                  'Enter kilometers driven (greater than 0).',
                );
              });
              return;
            }
            if (liters == null || liters <= 0) {
              setState(() {
                _validationError = l10n.pick(
                  'Ingresa los litros repostados (mayor a 0).',
                  'Enter liters refueled (greater than 0).',
                );
              });
              return;
            }
            var cost = _parseNum(_costController);
            final price = _parseNum(_pricePerLiterController);
            if (cost == null && price != null && price > 0) {
              cost = liters * price;
            }
            final entry = FuelLogEntry(
              id: widget.existing?.id ??
                  'FUEL-${DateTime.now().millisecondsSinceEpoch}',
              date: _selectedDate,
              odometerKm: widget.existing?.odometerKm ?? 0.0,
              tripDistanceKm: distance,
              liters: liters,
              totalCostMxn: cost,
              fullTank: true,
              fuelGrade: _selectedGrade,
              station: _stationController.text.trim(),
              notes: _notesController.text.trim(),
            );
            Navigator.of(context).pop(entry);
          },
          child: Text(l10n.pick('GUARDAR', 'SAVE')),
        ),
      ],
    );
  }
}

class _TankCapacityDialog extends StatefulWidget {
  final double initialCapacityLiters;

  const _TankCapacityDialog({required this.initialCapacityLiters});

  @override
  State<_TankCapacityDialog> createState() => _TankCapacityDialogState();
}

class _TankCapacityDialogState extends State<_TankCapacityDialog> {
  static const List<double> _presets = <double>[45, 50, 55, 60];
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: widget.initialCapacityLiters.toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        l10n.pick('Capacidad del Tanque (L)', 'Fuel Tank Capacity (L)'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _presets
                .map(
                  (preset) => ActionChip(
                    label: Text('${preset.toStringAsFixed(0)} L'),
                    onPressed: () {
                      _ctrl.text = preset.toStringAsFixed(0);
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l10n.pick(
                'Capacidad (20 a 120 litros)',
                'Capacity (20 to 120 liters)',
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.pick('CANCELAR', 'CANCEL')),
        ),
        ElevatedButton(
          onPressed: () {
            final parsed = double.tryParse(_ctrl.text.trim());
            if (parsed == null) return;
            Navigator.of(context).pop(parsed.clamp(20.0, 120.0));
          },
          child: Text(l10n.pick('GUARDAR', 'SAVE')),
        ),
      ],
    );
  }
}

class _FuelTrendChart extends StatelessWidget {
  final List<FuelTrendPoint> points;
  final double? averageKmPerLiter;
  final Color lineColor;
  final Color averageColor;
  final Color bgColor;
  final Color borderColor;
  final Color subtleTextColor;
  final String title;

  const _FuelTrendChart({
    required this.points,
    required this.averageKmPerLiter,
    required this.lineColor,
    required this.averageColor,
    required this.bgColor,
    required this.borderColor,
    required this.subtleTextColor,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    final visible =
        points.length > 12 ? points.sublist(points.length - 12) : points;
    var minVal = visible.first.kmPerLiter;
    var maxVal = visible.first.kmPerLiter;
    for (final p in visible) {
      if (p.kmPerLiter < minVal) minVal = p.kmPerLiter;
      if (p.kmPerLiter > maxVal) maxVal = p.kmPerLiter;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: subtleTextColor,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Text(
                '${minVal.toStringAsFixed(1)}–${maxVal.toStringAsFixed(1)} km/L',
                style: AppTheme.telemetryNumericStyle(
                  fontSize: 10.5,
                  color: lineColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 92,
            width: double.infinity,
            child: CustomPaint(
              painter: _FuelTrendChartPainter(
                points: visible,
                averageKmPerLiter: averageKmPerLiter,
                lineColor: lineColor,
                averageColor: averageColor,
                gridColor: borderColor,
                bgColor: bgColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FuelTrendChartPainter extends CustomPainter {
  final List<FuelTrendPoint> points;
  final double? averageKmPerLiter;
  final Color lineColor;
  final Color averageColor;
  final Color gridColor;
  final Color bgColor;

  _FuelTrendChartPainter({
    required this.points,
    required this.averageKmPerLiter,
    required this.lineColor,
    required this.averageColor,
    required this.gridColor,
    required this.bgColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;

    var minVal = points.first.kmPerLiter;
    var maxVal = points.first.kmPerLiter;
    for (final p in points) {
      if (p.kmPerLiter < minVal) minVal = p.kmPerLiter;
      if (p.kmPerLiter > maxVal) maxVal = p.kmPerLiter;
    }
    if (averageKmPerLiter != null) {
      if (averageKmPerLiter! < minVal) minVal = averageKmPerLiter!;
      if (averageKmPerLiter! > maxVal) maxVal = averageKmPerLiter!;
    }
    if ((maxVal - minVal) < 0.8) {
      minVal -= 0.5;
      maxVal += 0.5;
    } else {
      final pad = (maxVal - minVal) * 0.12;
      minVal -= pad;
      maxVal += pad;
    }
    final range = maxVal - minVal;

    const topPad = 8.0;
    const bottomPad = 8.0;
    const horizPad = 6.0;
    final drawHeight = size.height - topPad - bottomPad;
    final drawWidth = size.width - (horizPad * 2);

    double yFor(double v) =>
        topPad + drawHeight * (1.0 - ((v - minVal) / range).clamp(0.0, 1.0));

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(horizPad, yFor(minVal)),
      Offset(size.width - horizPad, yFor(minVal)),
      gridPaint,
    );
    canvas.drawLine(
      Offset(horizPad, yFor(maxVal)),
      Offset(size.width - horizPad, yFor(maxVal)),
      gridPaint,
    );

    if (averageKmPerLiter != null) {
      final avgY = yFor(averageKmPerLiter!);
      final avgPaint = Paint()
        ..color = averageColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.2;
      const dashLen = 5.0;
      const dashGap = 4.0;
      var x = horizPad;
      while (x < size.width - horizPad) {
        final nextX = (x + dashLen).clamp(horizPad, size.width - horizPad);
        canvas.drawLine(Offset(x, avgY), Offset(nextX, avgY), avgPaint);
        x += dashLen + dashGap;
      }
    }

    final offsets = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = horizPad + (drawWidth * i / (points.length - 1));
      final y = yFor(points[i].kmPerLiter);
      offsets.add(Offset(x, y));
    }

    final areaPath = Path()..moveTo(offsets.first.dx, size.height - bottomPad);
    final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (var i = 0; i < offsets.length; i++) {
      areaPath.lineTo(offsets[i].dx, offsets[i].dy);
      if (i > 0) linePath.lineTo(offsets[i].dx, offsets[i].dy);
    }
    areaPath
      ..lineTo(offsets.last.dx, size.height - bottomPad)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          lineColor.withValues(alpha: 0.28),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(areaPath, fillPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    final dotPaint = Paint()..color = lineColor;
    final haloPaint = Paint()..color = bgColor;
    for (final pt in offsets) {
      canvas.drawCircle(pt, 4.2, haloPaint);
      canvas.drawCircle(pt, 3.0, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _FuelTrendChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.averageKmPerLiter != averageKmPerLiter ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.averageColor != averageColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.bgColor != bgColor;
  }
}
