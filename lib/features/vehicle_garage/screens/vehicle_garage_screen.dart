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
    final l10n = context.l10n;
    final garageState = ref.watch(vehicleGarageProvider);
    final garageNotifier = ref.read(vehicleGarageProvider.notifier);
    final currentOdoKm = ref.watch(
      fcmTopicsProvider.select((s) => s.vehicleOdometerKm),
    );
    final config = garageState.engineConfig;
    final fuelSummary = garageState.fuelSummary;
    final primary = Theme.of(context).colorScheme.primary;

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
                                label: Text(
                                  l10n.pick('REGISTRAR CARGA', 'ADD FILL-UP'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              _GarageStatChip(
                                label: l10n.pick('ÚLTIMO', 'LAST'),
                                value: fuelSummary.lastKmPerLiter != null
                                    ? '${fuelSummary.lastKmPerLiter!.toStringAsFixed(1)} km/L'
                                    : '--',
                                color: RenaultSportPalette.oemShiftGreen,
                              ),
                              _GarageStatChip(
                                label: l10n.pick('PROMEDIO', 'AVERAGE'),
                                value: fuelSummary.averageKmPerLiter != null
                                    ? '${fuelSummary.averageKmPerLiter!.toStringAsFixed(1)} km/L'
                                    : '--',
                                color: primary,
                              ),
                              _GarageStatChip(
                                label: l10n.pick('LITROS', 'LITERS'),
                                value:
                                    '${fuelSummary.totalLiters.toStringAsFixed(1)} L',
                                color: RenaultSportPalette.siriusLiquidYellow,
                              ),
                              _GarageStatChip(
                                label: l10n.pick('GASTO TOTAL', 'TOTAL COST'),
                                value:
                                    '\$${fuelSummary.totalFuelSpentMxn.toStringAsFixed(0)}',
                                color: Colors.cyanAccent,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (garageState.fuelLogs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  l10n.pick(
                                    'Registra al menos 2 cargas con tanque lleno para calcular tu consumo real en km/L.',
                                    'Log at least 2 full-tank fill-ups to calculate your real fuel economy (km/L).',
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
                                    '${entry.totalCostMxn != null ? ' • \$${entry.totalCostMxn!.toStringAsFixed(0)}' : ''}'
                                    '${entry.fullTank ? ' • ${l10n.pick('Tanque lleno', 'Full tank')}' : ' • ${l10n.pick('Carga parcial', 'Partial fill')}'}'
                                    '${entry.notes.isNotEmpty ? '\n${entry.notes}' : ''}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: IconButton(
                                    tooltip: l10n.pick(
                                      'Eliminar carga',
                                      'Delete fill-up',
                                    ),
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
    final l10n = context.l10n;
    return AlertDialog(
      title:
          Text(l10n.pick('Registrar Carga de Combustible', 'Log Fuel Fill-Up')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _odoController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText:
                    l10n.pick('Odómetro actual (km)', 'Current odometer (km)'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _litersController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText:
                    l10n.pick('Litros cargados (L)', 'Liters filled (L)'),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _costController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: l10n.pick(
                    'Costo total (opcional)', 'Total cost (optional)'),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.pick(
                  'Tanque lleno (calcula km/L)',
                  'Full tank (calculates km/L)',
                ),
                style: const TextStyle(fontSize: 12.5),
              ),
              value: _fullTank,
              onChanged: (v) => setState(() => _fullTank = v),
            ),
            TextField(
              controller: _notesController,
              decoration: InputDecoration(
                labelText: l10n.pick(
                  'Octanaje / Estación (opcional)',
                  'Octane / Station (optional)',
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
          child: Text(l10n.pick('GUARDAR', 'SAVE')),
        ),
      ],
    );
  }
}
