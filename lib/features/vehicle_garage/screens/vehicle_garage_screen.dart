import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/launcher/car_launcher_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../cloud_sync_fcm/fcm_notification_service.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/cabin_audio_alert_service.dart';
import '../models/vehicle_garage_models.dart';
import '../providers/vehicle_garage_providers.dart';

/// Apartado **GARAGE**:
/// 1) Identidad del vehículo y selector libre de skins del tacómetro.
/// 2) Configuración editable del motor F4R 736 (frío, VVT, Shift-Light y corte).
/// 3) Bitácora de mantenimiento con sincronización al odómetro.
/// 4) Registro de cargas de combustible y cálculo automático de rendimiento (km/L).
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
    double currentOdoKm,
  ) async {
    final result = await showDialog<FuelLogEntry>(
      context: context,
      builder: (_) => _AddFuelDialog(initialOdometerKm: currentOdoKm),
    );
    if (result != null) {
      await notifier.addFuelLog(result);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final garageState = ref.watch(vehicleGarageProvider);
    final garageNotifier = ref.read(vehicleGarageProvider.notifier);
    final activeSkin = ref.watch(clusterSkinProvider);
    final currentOdoKm = ref.watch(
      fcmTopicsProvider.select((s) => s.vehicleOdometerKm),
    );
    final config = garageState.engineConfig;
    final fuelSummary = garageState.fuelSummary;
    final audioAlerts = ref.watch(cabinAudioAlertProvider);
    final audioAlertsNotifier = ref.read(cabinAudioAlertProvider.notifier);
    final obdAdapter = ref.watch(obdConnectionModeProvider);
    final obdNotifier = ref.read(obdConnectionModeProvider.notifier);
    final launcherService = ref.read(carLauncherServiceProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Cabecera del vehículo + Selector libre de skins
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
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
                          OutlinedButton.icon(
                            onPressed: () => _openEditVehicleIdentityDialog(
                              context,
                              garageNotifier,
                              config,
                            ),
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            label: const Text('EDITAR VEHÍCULO'),
                          ),
                        ],
                      ),
                      const Divider(height: 22),
                      Text(
                        'CARÁTULAS DEL TACÓMETRO (TODAS DESBLOQUEADAS)',
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: 13,
                          color: primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: ClusterSkinEdition.values.map((skin) {
                          final selected = activeSkin == skin;
                          return ChoiceChip(
                            selected: selected,
                            selectedColor: skin.primaryDialColor.withValues(
                              alpha: 0.22,
                            ),
                            side: BorderSide(
                              color: selected
                                  ? skin.primaryDialColor
                                  : (isDark ? Colors.white24 : Colors.black26),
                            ),
                            avatar: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: skin.primaryDialColor,
                                border: Border.all(
                                  color: skin.needleColor,
                                  width: 2,
                                ),
                              ),
                            ),
                            label: Text(
                              selected ? '${skin.label} (ACTIVO)' : skin.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            onSelected: (_) => ref
                                .read(clusterSkinProvider.notifier)
                                .selectSkin(skin),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 2. Umbrales editables del motor F4R 736 y Shift-Light
              Card(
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
                            'PARÁMETROS DE MOTOR Y SHIFT-LIGHT',
                            style: AppTheme.renaultSportHeaderStyle(
                              fontSize: 15,
                              color: primary,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: garageNotifier.resetEngineConfigToOem,
                            icon: const Icon(Icons.restore_rounded, size: 16),
                            label: const Text('RESTAURAR OEM F4R'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Los ajustes se reflejan de inmediato en las zonas del tacómetro, Shift-Light y alerta de motor frío.',
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      _ThresholdSliderRow(
                        label: 'Motor caliente a partir de',
                        valueLabel: '${config.coldTempThresholdC.round()} °C',
                        value: config.coldTempThresholdC,
                        min: 60,
                        max: 85,
                        divisions: 25,
                        accentColor: RenaultSportPalette.coldEngineAmber,
                        onChanged: (v) => garageNotifier.updateEngineConfig(
                          config.copyWith(coldTempThresholdC: v.roundToDouble()),
                        ),
                      ),
                      _ThresholdSliderRow(
                        label: 'Límite RPM con motor frío',
                        valueLabel: '${config.coldRpmLimit.round()} RPM',
                        value: config.coldRpmLimit,
                        min: 3500,
                        max: 6000,
                        divisions: 25,
                        accentColor: RenaultSportPalette.coldEngineAmber,
                        onChanged: (v) => garageNotifier.updateEngineConfig(
                          config.copyWith(
                            coldRpmLimit: (v / 100).round() * 100.0,
                          ),
                        ),
                      ),
                      _ThresholdSliderRow(
                        label: 'Entrada de decalador VVT',
                        valueLabel: '${config.vvtActivationRpm.round()} RPM',
                        value: config.vvtActivationRpm,
                        min: 4500,
                        max: 6000,
                        divisions: 30,
                        accentColor: primary,
                        onChanged: (v) => garageNotifier.updateEngineConfig(
                          config.copyWith(
                            vvtActivationRpm: (v / 50).round() * 50.0,
                          ),
                        ),
                      ),
                      _ThresholdSliderRow(
                        label: 'Testigo verde Shift-Light',
                        valueLabel: '${config.shiftLightRpm.round()} RPM',
                        value: config.shiftLightRpm,
                        min: 5500,
                        max: (config.redlineRpm - 250).clamp(5500.0, 7400.0),
                        divisions: (((config.redlineRpm - 250).clamp(5500.0, 7400.0) -
                                    5500) /
                                50)
                            .round()
                            .clamp(1, 50),
                        accentColor: RenaultSportPalette.oemShiftGreen,
                        onChanged: (v) => garageNotifier.updateEngineConfig(
                          config.copyWith(
                            shiftLightRpm: (v / 50).round() * 50.0,
                          ),
                        ),
                      ),
                      _ThresholdSliderRow(
                        label: 'Zona roja / Corte de inyección',
                        valueLabel: '${config.redlineRpm.round()} RPM',
                        value: config.redlineRpm,
                        min: 6200,
                        max: 7800,
                        divisions: 32,
                        accentColor: RenaultSportPalette.revLimiterRed,
                        onChanged: (v) => garageNotifier.updateEngineConfig(
                          config.copyWith(
                            redlineRpm: (v / 50).round() * 50.0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 3. Alertas Audibles en Cabina y Automatización del Car Launcher
              Card(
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
                            'ALERTAS AUDIBLES Y AUTOMATIZACIÓN',
                            style: AppTheme.renaultSportHeaderStyle(
                              fontSize: 15,
                              color: primary,
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: audioAlertsNotifier.testShiftBeep,
                                icon: const Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 16,
                                ),
                                label: const Text('PROBAR SHIFT'),
                              ),
                              OutlinedButton.icon(
                                onPressed: audioAlertsNotifier.testVoiceAlert,
                                icon: const Icon(
                                  Icons.record_voice_over_rounded,
                                  size: 16,
                                ),
                                label: const Text('PROBAR VOZ'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Alertas audibles en cabina'),
                        subtitle: const Text(
                          'Tonos sintetizados sin pausar tu música y avisos de voz en español.',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: audioAlerts.enabled,
                        onChanged: (v) => audioAlertsNotifier.updateSettings(
                          audioAlerts.copyWith(enabled: v),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Shift-Light sonoro progresivo'),
                        subtitle: const Text(
                          'Tono al entrar en zona de cambio, frío o corte de inyección.',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: audioAlerts.shiftBeepEnabled,
                        onChanged: audioAlerts.enabled
                            ? (v) => audioAlertsNotifier.updateSettings(
                                  audioAlerts.copyWith(shiftBeepEnabled: v),
                                )
                            : null,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Aviso de voz por sobrecalentamiento'),
                        value: audioAlerts.overheatVoiceEnabled,
                        onChanged: audioAlerts.enabled
                            ? (v) => audioAlertsNotifier.updateSettings(
                                  audioAlerts.copyWith(overheatVoiceEnabled: v),
                                )
                            : null,
                      ),
                      if (audioAlerts.overheatVoiceEnabled)
                        _ThresholdSliderRow(
                          label: 'Umbral de alerta térmica',
                          valueLabel:
                              '${audioAlerts.overheatThresholdC.round()} °C',
                          value: audioAlerts.overheatThresholdC,
                          min: 95,
                          max: 112,
                          divisions: 17,
                          accentColor: RenaultSportPalette.revLimiterRed,
                          onChanged: (v) => audioAlertsNotifier.updateSettings(
                            audioAlerts.copyWith(
                              overheatThresholdC: v.roundToDouble(),
                            ),
                          ),
                        ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Aviso de voz por voltaje bajo'),
                        value: audioAlerts.lowVoltageVoiceEnabled,
                        onChanged: audioAlerts.enabled
                            ? (v) => audioAlertsNotifier.updateSettings(
                                  audioAlerts.copyWith(
                                    lowVoltageVoiceEnabled: v,
                                  ),
                                )
                            : null,
                      ),
                      if (audioAlerts.lowVoltageVoiceEnabled)
                        _ThresholdSliderRow(
                          label: 'Umbral de voltaje bajo',
                          valueLabel:
                              '${audioAlerts.lowVoltageThresholdV.toStringAsFixed(1)} V',
                          value: audioAlerts.lowVoltageThresholdV,
                          min: 11.0,
                          max: 12.6,
                          divisions: 16,
                          accentColor: RenaultSportPalette.coldEngineAmber,
                          onChanged: (v) => audioAlertsNotifier.updateSettings(
                            audioAlerts.copyWith(
                              lowVoltageThresholdV:
                                  double.parse(v.toStringAsFixed(1)),
                            ),
                          ),
                        ),
                      _ThresholdSliderRow(
                        label: 'Volumen de tonos de cabina',
                        valueLabel: '${(audioAlerts.beepVolume * 100).round()}%',
                        value: audioAlerts.beepVolume,
                        min: 0.2,
                        max: 1.0,
                        divisions: 16,
                        accentColor: primary,
                        onChanged: (v) => audioAlertsNotifier.updateSettings(
                          audioAlerts.copyWith(beepVolume: v),
                        ),
                      ),
                      const Divider(height: 20),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Auto-conectar ELM327 al abrir o reanudar',
                        ),
                        subtitle: const Text(
                          'Enlaza automáticamente con tu adaptador Bluetooth al iniciar o volver a la app.',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: obdAdapter.autoConnectEnabled,
                        onChanged: obdNotifier.setAutoConnectEnabled,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Auto-guardar sesión en Blackbox al apagar el motor',
                        ),
                        subtitle: const Text(
                          'Respalda automáticamente tus picos cuando la ECU corta contacto.',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: obdAdapter.autoSaveOnEngineOff,
                        onChanged: obdNotifier.setAutoSaveOnEngineOff,
                      ),
                      if (obdAdapter.lastAutoSaveSummary != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          obdAdapter.lastAutoSaveSummary!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: RenaultSportPalette.oemShiftGreen,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed:
                            launcherService.openAndroid17DefaultLauncherSelector,
                        icon: const Icon(Icons.home_rounded, size: 18),
                        label: const Text('ESTABLECER COMO CAR LAUNCHER ANDROID'),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 3. Bitácora de Mantenimiento + Registro de Combustible (2 columnas en tablet)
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
                                'BITÁCORA DE MANTENIMIENTO (${garageState.maintenanceLogs.length})',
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
                                label: const Text('AGREGAR SERVICIO'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (garageState.maintenanceLogs.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  'Sin servicios registrados aún. Registra cambios de aceite, bujías, distribución o frenos.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12.5),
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
                                    '${entry.costMxn != null ? ' • \$${entry.costMxn!.toStringAsFixed(0)} MXN' : ''}'
                                    '${entry.notes.isNotEmpty ? '\n${entry.notes}' : ''}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Eliminar registro',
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
                                'COMBUSTIBLE Y RENDIMIENTO',
                                style: AppTheme.renaultSportHeaderStyle(
                                  fontSize: 15,
                                  color: RenaultSportPalette.oemShiftGreen,
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: () => _openAddFuelDialog(
                                  context,
                                  garageNotifier,
                                  currentOdoKm,
                                ),
                                icon: const Icon(
                                  Icons.local_gas_station_rounded,
                                  size: 17,
                                ),
                                label: const Text('REGISTRAR CARGA'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              _GarageStatChip(
                                label: 'ÚLTIMO',
                                value: fuelSummary.lastKmPerLiter != null
                                    ? '${fuelSummary.lastKmPerLiter!.toStringAsFixed(1)} km/L'
                                    : '--',
                                color: RenaultSportPalette.oemShiftGreen,
                              ),
                              _GarageStatChip(
                                label: 'PROMEDIO',
                                value: fuelSummary.averageKmPerLiter != null
                                    ? '${fuelSummary.averageKmPerLiter!.toStringAsFixed(1)} km/L'
                                    : '--',
                                color: primary,
                              ),
                              _GarageStatChip(
                                label: 'LITROS',
                                value:
                                    '${fuelSummary.totalLiters.toStringAsFixed(1)} L',
                                color: RenaultSportPalette.siriusLiquidYellow,
                              ),
                              _GarageStatChip(
                                label: 'GASTO TOTAL',
                                value:
                                    '\$${fuelSummary.totalFuelSpentMxn.toStringAsFixed(0)}',
                                color: Colors.cyanAccent,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (garageState.fuelLogs.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  'Registra al menos 2 cargas con tanque lleno para calcular tu consumo real en km/L.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12.5),
                                ),
                              ),
                            )
                          else
                            Column(
                              children: garageState.fuelLogs.map((entry) {
                                final kml =
                                    fuelSummary.perEntryKmPerLiter[entry.id];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    backgroundColor: RenaultSportPalette
                                        .oemShiftGreen
                                        .withValues(alpha: 0.16),
                                    child: const Icon(
                                      Icons.local_gas_station_rounded,
                                      size: 19,
                                      color: RenaultSportPalette.oemShiftGreen,
                                    ),
                                  ),
                                  title: Text(
                                    '${entry.liters.toStringAsFixed(2)} L • ${entry.odometerKm.toStringAsFixed(0)} km'
                                    '${kml != null ? ' (${kml.toStringAsFixed(1)} km/L)' : ''}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${_formatDate(entry.date)}'
                                    '${entry.totalCostMxn != null ? ' • \$${entry.totalCostMxn!.toStringAsFixed(0)} MXN' : ''}'
                                    '${entry.fullTank ? ' • Tanque lleno' : ' • Carga parcial'}'
                                    '${entry.notes.isNotEmpty ? '\n${entry.notes}' : ''}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Eliminar carga',
                                    onPressed: () =>
                                        garageNotifier.deleteFuelLog(entry.id),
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

class _ThresholdSliderRow extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final Color accentColor;
  final ValueChanged<double> onChanged;

  const _ThresholdSliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.accentColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final safeMax = max <= min ? min + 1 : max;
    final clampedVal = value.clamp(min, safeMax);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            Text(
              valueLabel,
              style: AppTheme.telemetryNumericStyle(
                fontSize: 13,
                color: accentColor,
              ),
            ),
          ],
        ),
        Slider(
          value: clampedVal,
          min: min,
          max: safeMax,
          divisions: divisions,
          activeColor: accentColor,
          onChanged: onChanged,
        ),
      ],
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
    return AlertDialog(
      title: const Text('Datos del Vehículo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Modelo / Nombre',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _plateController,
              decoration: const InputDecoration(
                labelText: 'Motor / Placa / Serie',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CANCELAR'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(
            (_nameController.text.trim(), _plateController.text.trim()),
          ),
          child: const Text('GUARDAR'),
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
  void dispose() {
    _titleController.dispose();
    _odoController.dispose();
    _costController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Registrar Mantenimiento'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<MaintenanceCategory>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: MaintenanceCategory.values
                  .map(
                    (c) => DropdownMenuItem<MaintenanceCategory>(
                      value: c,
                      child: Text(c.label),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val == null) return;
                setState(() {
                  _category = val;
                  _titleController.text = val.label;
                });
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Descripción'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _odoController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Kilometraje (km)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _costController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Costo MXN (opcional)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notas (marca, taller, observaciones)',
              ),
            ),
            if (_category.syncsWithServiceTracker) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Reiniciar contador de alerta en ACCOUNT',
                  style: TextStyle(fontSize: 12.5),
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
          child: const Text('CANCELAR'),
        ),
        ElevatedButton(
          onPressed: () {
            final odo = double.tryParse(_odoController.text.trim()) ??
                widget.initialOdometerKm;
            final cost = double.tryParse(_costController.text.trim());
            final title = _titleController.text.trim().isEmpty
                ? _category.label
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
          child: const Text('GUARDAR'),
        ),
      ],
    );
  }
}

class _AddFuelDialog extends StatefulWidget {
  final double initialOdometerKm;

  const _AddFuelDialog({required this.initialOdometerKm});

  @override
  State<_AddFuelDialog> createState() => _AddFuelDialogState();
}

class _AddFuelDialogState extends State<_AddFuelDialog> {
  bool _fullTank = true;
  late final TextEditingController _odoController;
  late final TextEditingController _litersController;
  late final TextEditingController _costController;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    _odoController = TextEditingController(
      text: widget.initialOdometerKm.toStringAsFixed(0),
    );
    _litersController = TextEditingController();
    _costController = TextEditingController();
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _odoController.dispose();
    _litersController.dispose();
    _costController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Registrar Carga de Combustible'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _odoController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Odómetro actual (km)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _litersController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Litros cargados (L)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _costController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Total MXN (opcional)',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Tanque lleno (calcula km/L)',
                style: TextStyle(fontSize: 12.5),
              ),
              value: _fullTank,
              onChanged: (v) => setState(() => _fullTank = v),
            ),
            TextField(
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: 'Octanaje / Estación (opcional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CANCELAR'),
        ),
        ElevatedButton(
          onPressed: () {
            final liters = double.tryParse(_litersController.text.trim());
            if (liters == null || liters <= 0) return;
            final odo = double.tryParse(_odoController.text.trim()) ??
                widget.initialOdometerKm;
            final cost = double.tryParse(_costController.text.trim());
            final entry = FuelLogEntry(
              id: 'FUEL-${DateTime.now().millisecondsSinceEpoch}',
              date: DateTime.now(),
              odometerKm: odo,
              liters: liters,
              totalCostMxn: cost,
              fullTank: _fullTank,
              notes: _notesController.text.trim(),
            );
            Navigator.of(context).pop(entry);
          },
          child: const Text('GUARDAR'),
        ),
      ],
    );
  }
}
