import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../cloud_sync_fcm/blackbox_realtime_service.dart';
import '../../map_track/map_providers.dart';
import '../../sensors/g_force_sensor_service.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/elm327_service.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import '../providers/rs_readout_slots_provider.dart';
import '../providers/rs_trip_session_provider.dart';
import '../widgets/rs_retro_widgets.dart';

/// Sub-pestañas fijas del espacio principal R.S. Monitor.
enum RsRaceSubTab {
  instruments,
  gForces,
  performance,
  laps;

  String localizedLabel(AppL10n l10n) => switch (this) {
        RsRaceSubTab.instruments => l10n.pick('INSTRUMENTOS', 'INSTRUMENTS'),
        RsRaceSubTab.gForces => l10n.pick('FUERZAS G', 'G FORCES'),
        RsRaceSubTab.performance => l10n.pick('RENDIMIENTO', 'PERFORMANCE'),
        RsRaceSubTab.laps => l10n.pick('VUELTAS', 'LAPS'),
      };
}

class RsRaceSubTabNotifier extends Notifier<RsRaceSubTab> {
  @override
  RsRaceSubTab build() => RsRaceSubTab.instruments;

  void select(RsRaceSubTab tab) => state = tab;
}

final rsRaceSubTabProvider =
    NotifierProvider<RsRaceSubTabNotifier, RsRaceSubTab>(
  RsRaceSubTabNotifier.new,
);

/// Espacio completo **R.S. MONITOR / RENAULT LCD** con las 4 vistas sin scroll:
/// 1) INSTRUMENTS (Speed + Gear inverso + 3 barras horizontales + G plot)
/// 2) G FORCES (gráfica ±1G grande + 3 ejes Forward/Lateral/Vertical + calibrar)
/// 3) PERFORMANCE (6 tarjetas hold-3s 0-60 / 0-100 / ¼ milla / promedio / máxima / Pico G)
/// 4) LAPS (Vuelta actual gigante + Última / Mejor + Start / Mark / Stop)
class RsMonitorWorkspace extends ConsumerWidget {
  const RsMonitorWorkspace({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final subTab = ref.watch(rsRaceSubTabProvider);
    final subTabNotifier = ref.read(rsRaceSubTabProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RsSubTabBar<RsRaceSubTab>(
          items: RsRaceSubTab.values
              .map((t) => (value: t, label: t.localizedLabel(l10n)))
              .toList(),
          selected: subTab,
          onSelect: subTabNotifier.select,
        ),
        const SizedBox(height: 10),
        Expanded(
          child: switch (subTab) {
            RsRaceSubTab.instruments => const _RsInstrumentsTab(),
            RsRaceSubTab.gForces => const _RsGForcesTab(),
            RsRaceSubTab.performance => const _RsPerformanceTab(),
            RsRaceSubTab.laps => const _RsLapsTab(),
          },
        ),
      ],
    );
  }
}

class _RsInstrumentsTab extends ConsumerWidget {
  const _RsInstrumentsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final engineCfg = ref.watch(
      vehicleGarageProvider.select((s) => s.engineConfig),
    );
    final obdAdapter = ref.watch(obdConnectionModeProvider);
    final frame = ref.watch(obdTelemetryStreamProvider).valueOrNull;
    final obdActive = frame != null &&
        (frame.isSimulator ||
            obdAdapter.linkStatus == ObdLinkStatus.connectedEcuReady);
    final gState = ref.watch(gForceSensorProvider);
    final trip = ref.watch(tripSessionProvider);
    final hwProfile = ref.watch(
      appSettingsProvider.select((s) => s.hardwareProfile),
    );
    final isSim = obdAdapter.mode == ObdConnectionMode.trackSimulator;
    final missingImu =
        hwProfile.loaded && !hwProfile.hasAccelerometer && !isSim;

    final leftColumn = Column(
      children: [
        // Caja principal: SPEED + bloque inverso GEAR
        Expanded(
          flex: 15,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 74,
                child: RsHoldableReadingCard(
                  slotId: 'race_inst_0',
                  defaultMetric: RsMetricId.speedKmh,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  builder: (_, r, metric, eval) {
                    final hasTrip =
                        eval.tripAverage != null || eval.tripPeak != null;
                    final tripText = hasTrip
                        ? '${l10n.pick('PROM', 'AVG')} ${eval.tripAverage?.toStringAsFixed(metric.digits) ?? '--'} / ${l10n.pick('PICO', 'MAX')} ${eval.tripPeak?.toStringAsFixed(metric.digits) ?? '--'}'
                        : l10n.pick('SIN MUESTRAS EN VIAJE', 'NO TRIP SAMPLES');
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          metric.localizedLabel(l10n).toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.rsMatrixStyle(
                            fontSize: 16,
                            color: r.ink,
                          ),
                        ),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    eval.valueText,
                                    style: rsReadingTextStyle(
                                      r,
                                      fontSize: 52,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    eval.unitText,
                                    style: AppTheme.rsMatrixStyle(
                                      fontSize: 16,
                                      color: r.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Text(
                          '${eval.sourceLabel} · $tripText',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: r.muted,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 96,
                child: RsHoldableReadingCard(
                  slotId: 'race_gear',
                  defaultMetric: RsMetricId.gear,
                  padding: const EdgeInsets.all(6),
                  builder: (_, r, __, eval) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            l10n.pick('MARCHA', 'GEAR'),
                            style: AppTheme.rsMatrixStyle(
                              fontSize: 14,
                              color: r.ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: Container(
                            color: r.inverseBg,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.all(4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                eval.valueText,
                                style: rsReadingTextStyle(
                                  r,
                                  fontSize: 44,
                                  color: r.inverseFg,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // 3 Barras Horizontales apiladas
        Expanded(
          flex: 10,
          child: _buildBarSlot(
            l10n,
            slotId: 'race_inst_1',
            defaultMetric: RsMetricId.rpm,
            dynamicMax: engineCfg.shiftLightRpm,
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          flex: 10,
          child: _buildBarSlot(
            l10n,
            slotId: 'race_inst_2',
            defaultMetric: RsMetricId.throttleTps,
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          flex: 10,
          child: _buildBarSlot(
            l10n,
            slotId: 'race_inst_3',
            defaultMetric: RsMetricId.coolantTempC,
          ),
        ),
      ],
    );

    final rightGPanel = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: retro.panel,
        border: Border.all(
          color:
              retro.style == CockpitUiStyle.rsMonitor ? retro.ink : retro.line,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Text(
              l10n.pick('FUERZAS G', 'G FORCES'),
              style: AppTheme.rsMatrixStyle(fontSize: 18, color: retro.ink),
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: missingImu
                ? Center(
                    child: Text(
                      l10n.pick(
                        'SIN SENSOR IMU EN EQUIPO\nMANTÉN 3S UNA BARRA PARA CAMBIAR',
                        'NO IMU SENSOR ON DEVICE\nHOLD AN INSTRUMENT 3S TO SWAP',
                      ),
                      textAlign: TextAlign.center,
                      style: AppTheme.rsMatrixStyle(
                        fontSize: 12.5,
                        color: retro.muted,
                      ),
                    ),
                  )
                : RsDottedGForcePlot(gState: gState, trip: trip),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'F ${gState.longitudinalG.toStringAsFixed(2)} / L ${gState.lateralG.toStringAsFixed(2)} G · ${gState.isCalibrated ? 'CAL' : 'RAW'}',
              textAlign: TextAlign.center,
              style: AppTheme.rsMatrixStyle(fontSize: 14, color: retro.ink),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              l10n.pick(
                'MANTÉN UN INSTRUMENTO 3 S PARA CAMBIAR',
                'HOLD AN INSTRUMENT 3 S TO CHANGE',
              ),
              textAlign: TextAlign.center,
              style: AppTheme.rsMatrixStyle(fontSize: 11, color: retro.muted),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 44,
            child: RsActionButton(
              label: l10n.pick('ABRIR FUERZAS G', 'OPEN G FORCES'),
              fontSize: 15,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              onPressed: () => ref
                  .read(rsRaceSubTabProvider.notifier)
                  .select(RsRaceSubTab.gForces),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RsShiftLightBar(
          rpm: obdActive ? frame.rpm : 0.0,
          shiftRpm: engineCfg.shiftLightRpm,
          rpmAvailable: obdActive,
        ),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 640) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 62, child: leftColumn),
                    const SizedBox(width: 10),
                    Expanded(flex: 38, child: rightGPanel),
                  ],
                );
              }
              return Column(
                children: [
                  Expanded(flex: 60, child: leftColumn),
                  const SizedBox(height: 8),
                  Expanded(flex: 40, child: rightGPanel),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildBarSlot(
    AppL10n l10n, {
    required String slotId,
    required RsMetricId defaultMetric,
    double? dynamicMax,
  }) {
    return RsHoldableReadingCard(
      slotId: slotId,
      defaultMetric: defaultMetric,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      builder: (_, retro, metric, eval) {
        return Row(
          children: [
            SizedBox(
              width: 112,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  metric.localizedLabel(l10n).toUpperCase(),
                  style: AppTheme.rsMatrixStyle(fontSize: 16, color: retro.ink),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: RsHorizontalBarGauge(
                value: eval.numericValue,
                minScale: metric.minScale,
                maxScale: dynamicMax ?? metric.maxScale,
                tripAverage: eval.tripAverage,
                tripPeak: eval.tripPeak,
                available: eval.available,
                height: 22,
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 108,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      eval.valueText,
                      style: rsReadingTextStyle(retro, fontSize: 28),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      eval.unitText,
                      style: AppTheme.rsMatrixStyle(
                        fontSize: 13,
                        color: retro.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RsGForcesTab extends ConsumerWidget {
  const _RsGForcesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final gState = ref.watch(gForceSensorProvider);
    final trip = ref.watch(tripSessionProvider);

    final plotCard = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: retro.panel,
        border: Border.all(
          color:
              retro.style == CockpitUiStyle.rsMonitor ? retro.ink : retro.line,
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Text(
            l10n.pick('ACELERACIÓN', 'ACCELERATION'),
            style: AppTheme.rsMatrixStyle(fontSize: 18, color: retro.ink),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: RsDottedGForcePlot(gState: gState, trip: trip),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              l10n.pick(
                'PROMEDIO PUNTEADO · PICOS DISCONTINUOS · ±1 G',
                'DOTTED AVG · DASHED PEAKS · ±1 G',
              ),
              style: AppTheme.rsMatrixStyle(fontSize: 13, color: retro.muted),
            ),
          ),
        ],
      ),
    );

    final rightSide = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: RsHoldableReadingCard(
                  slotId: 'gforces_forward',
                  defaultMetric: RsMetricId.forwardG,
                  builder: (_, r, metric, eval) => _GCardBody(
                    label: metric.localizedLabel(l10n),
                    value: eval.valueText,
                    avgAbs: trip.forwardG.samples > 0
                        ? trip.forwardG.averageAbs.toStringAsFixed(2)
                        : '--',
                    peak: trip.forwardG.samples > 0
                        ? trip.forwardG.peakAbs.toStringAsFixed(2)
                        : '--',
                    retro: r,
                    l10n: l10n,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RsHoldableReadingCard(
                  slotId: 'gforces_lateral',
                  defaultMetric: RsMetricId.lateralG,
                  builder: (_, r, metric, eval) => _GCardBody(
                    label: metric.localizedLabel(l10n),
                    value: eval.valueText,
                    avgAbs: trip.lateralG.samples > 0
                        ? trip.lateralG.averageAbs.toStringAsFixed(2)
                        : '--',
                    peak: trip.lateralG.samples > 0
                        ? trip.lateralG.peakAbs.toStringAsFixed(2)
                        : '--',
                    retro: r,
                    l10n: l10n,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RsHoldableReadingCard(
                  slotId: 'gforces_vertical',
                  defaultMetric: RsMetricId.verticalG,
                  builder: (_, r, metric, eval) => _GCardBody(
                    label: metric.localizedLabel(l10n),
                    value: eval.valueText,
                    avgAbs: trip.verticalG.samples > 0
                        ? trip.verticalG.averageAbs.toStringAsFixed(2)
                        : '--',
                    peak: trip.verticalG.samples > 0
                        ? trip.verticalG.peakAbs.toStringAsFixed(2)
                        : '--',
                    retro: r,
                    l10n: l10n,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${gState.isCalibrated ? l10n.pick('CALIBRADO · GRAVEDAD REMOVIDA', 'CALIBRATED · GRAVITY REMOVED') : l10n.pick('SIN CALIBRAR EN REPOSO', 'UNTOUCHED · CALIBRATE AT REST')} · ${gState.sampleRateHz.toStringAsFixed(1)} HZ',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.rsMatrixStyle(fontSize: 13.5, color: retro.ink),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 52,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('CALIBRAR EN REPOSO', 'CALIBRATE AT REST'),
                  fontSize: 15,
                  onPressed: () async {
                    await ref
                        .read(gForceSensorProvider.notifier)
                        .calibrateZeroAtCurrentReading();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            l10n.pick(
                              'Cero G calibrado en posición actual.',
                              'G-force zero calibrated at rest.',
                            ),
                          ),
                        ),
                      );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('GUARDAR PICO G', 'SAVE PEAK G'),
                  fontSize: 15,
                  onPressed: () async {
                    await ref
                        .read(blackboxRealtimeProvider.notifier)
                        .syncCurrentSessionToCloud();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            l10n.pick(
                              'Sesión G guardada en Blackbox (${gState.peakG.toStringAsFixed(2)}G).',
                              'G-force snapshot saved to Blackbox (${gState.peakG.toStringAsFixed(2)}G).',
                            ),
                          ),
                        ),
                      );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.pick(
            'MANTÉN CUALQUIER TARJETA 3 S PARA CAMBIAR MÉTRICA.',
            'HOLD ANY CARD 3 S TO SWAP METRIC.',
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.rsMatrixStyle(fontSize: 11.5, color: retro.muted),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 640) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 42, child: plotCard),
              const SizedBox(width: 12),
              Expanded(flex: 58, child: rightSide),
            ],
          );
        }
        return Column(
          children: [
            Expanded(flex: 48, child: plotCard),
            const SizedBox(height: 8),
            Expanded(flex: 52, child: rightSide),
          ],
        );
      },
    );
  }
}

class _GCardBody extends StatelessWidget {
  final String label;
  final String value;
  final String avgAbs;
  final String peak;
  final RsRetroPalette retro;
  final AppL10n l10n;

  const _GCardBody({
    required this.label,
    required this.value,
    required this.avgAbs,
    required this.peak,
    required this.retro,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label.toUpperCase(),
            style: AppTheme.rsMatrixStyle(fontSize: 15, color: retro.ink),
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: rsReadingTextStyle(retro, fontSize: 42),
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'G',
              style: AppTheme.rsMatrixStyle(fontSize: 13, color: retro.ink),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${l10n.pick('PROM ABS', 'AVG ABS')} $avgAbs',
                style:
                    AppTheme.rsMatrixStyle(fontSize: 11.5, color: retro.muted),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${l10n.pick('PICO', 'PEAK')} $peak',
                style:
                    AppTheme.rsMatrixStyle(fontSize: 11.5, color: retro.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RsPerformanceTab extends ConsumerWidget {
  const _RsPerformanceTab();

  Future<void> _openRaceSetupDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final l10n = context.l10n;
    final sprint = ref.read(zeroToHundredSprintProvider);
    final garage = ref.read(vehicleGarageProvider);
    var dist = sprint.targetDistanceMeters;
    var shiftRpm = garage.engineConfig.shiftLightRpm.round();
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: Text(
                l10n.pick('CONFIGURACIÓN RACE', 'RACE SETUP'),
                style: AppTheme.rsMatrixStyle(fontSize: 18, color: retro.ink),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.pick('DISTANCIA OBJETIVO', 'DISTANCE TARGET'),
                    style:
                        AppTheme.rsMatrixStyle(fontSize: 14, color: retro.ink),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: const <({double m, String label})>[
                      (m: 100.0, label: '100 M'),
                      (m: 201.168, label: '⅛ MI'),
                      (m: 400.0, label: '400 M'),
                      (m: 402.336, label: '¼ MI'),
                    ].map((opt) {
                      final sel = (dist - opt.m).abs() < 0.5;
                      return ChoiceChip(
                        showCheckmark: false,
                        selected: sel,
                        label: Text(opt.label),
                        onSelected: (_) => setState(() => dist = opt.m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'SHIFT-LIGHT: $shiftRpm RPM',
                    style:
                        AppTheme.rsMatrixStyle(fontSize: 14, color: retro.ink),
                  ),
                  Slider(
                    value: shiftRpm.toDouble().clamp(5500, 7250),
                    min: 5500,
                    max: 7250,
                    divisions: 35,
                    onChanged: (v) => setState(() => shiftRpm = v.round()),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(l10n.pick('CANCELAR', 'CANCEL')),
                ),
                ElevatedButton(
                  onPressed: () async {
                    ref
                        .read(zeroToHundredSprintProvider.notifier)
                        .setTargetDistanceMeters(dist);
                    await ref
                        .read(vehicleGarageProvider.notifier)
                        .updateEngineConfig(
                          garage.engineConfig.copyWith(
                            shiftLightRpm: shiftRpm.toDouble(),
                          ),
                        );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: Text(l10n.pick('GUARDAR', 'SAVE')),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final sprint = ref.watch(zeroToHundredSprintProvider);
    final sprintNotifier = ref.read(zeroToHundredSprintProvider.notifier);

    final statusText = switch (sprint.phase) {
      ZeroToHundredPhase.waitingForStop => l10n.pick(
          'DETENTE POR COMPLETO (≤ 2.5 KM/H) PARA ARMAR EL LANZAMIENTO.',
          'COME TO A STANDSTILL (≤ 2.5 KM/H) TO ARM LAUNCH.',
        ),
      ZeroToHundredPhase.armedReady => l10n.pick(
          'ARMADO · ACELERA (> 4 KM/H) PARA INICIAR CRONÓMETRO.',
          'ARMED · ACCELERATE (> 4 KM/H) TO TRIGGER TIMER.',
        ),
      ZeroToHundredPhase.running =>
        '${l10n.pick('EN CURSO', 'RUNNING')} · ${sprint.elapsedSec.toStringAsFixed(2)} S · ${sprint.liveSpeedKmh.round()} KM/H',
      ZeroToHundredPhase.completed =>
        '0–100 COMPLETADO · ${sprint.lastCompletedSec?.toStringAsFixed(2) ?? '--'} S (${sprint.runDistanceMeters.toStringAsFixed(0)} M)',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: retro.line)),
          ),
          child: Text(
            statusText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.rsMatrixStyle(fontSize: 13.5, color: retro.ink),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Column(
            children: [
              Expanded(
                flex: 55,
                child: Row(
                  children: [
                    Expanded(
                      child: _perfSlot(
                        'perf_0',
                        RsMetricId.zeroToSixty,
                        l10n,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _perfSlot(
                        'perf_1',
                        RsMetricId.zeroToHundred,
                        l10n,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _perfSlot(
                        'perf_2',
                        RsMetricId.quarterMile,
                        l10n,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                flex: 45,
                child: Row(
                  children: [
                    Expanded(
                      child: _perfSlot(
                        'perf_3',
                        RsMetricId.tripAvgSpeed,
                        l10n,
                        compact: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _perfSlot(
                        'perf_4',
                        RsMetricId.tripTopSpeed,
                        l10n,
                        compact: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _perfSlot(
                        'perf_5',
                        RsMetricId.peakG,
                        l10n,
                        compact: true,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 52,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('ARMAR EN REPOSO', 'ARM AT STANDSTILL'),
                  fontSize: 15,
                  active: sprint.phase == ZeroToHundredPhase.armedReady,
                  onPressed: sprint.liveSpeedKmh <=
                          ZeroToHundredSprintNotifier.armStopThresholdKmh
                      ? sprintNotifier.armManually
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('REINICIAR', 'CANCEL RUN'),
                  fontSize: 15,
                  onPressed: sprint.phase == ZeroToHundredPhase.running ||
                          sprint.phase == ZeroToHundredPhase.completed
                      ? sprintNotifier.resetSprint
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('CONFIG. RACE', 'RACE SETUP'),
                  fontSize: 15,
                  onPressed: () => _openRaceSetupDialog(context, ref),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _perfSlot(
    String slotId,
    RsMetricId defaultMetric,
    AppL10n l10n, {
    bool compact = false,
  }) {
    return RsHoldableReadingCard(
      slotId: slotId,
      defaultMetric: defaultMetric,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      builder: (_, retro, metric, eval) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                metric.localizedLabel(l10n).toUpperCase(),
                style: AppTheme.rsMatrixStyle(fontSize: 15, color: retro.ink),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    eval.valueText,
                    style: rsReadingTextStyle(
                      retro,
                      fontSize: compact ? 36 : 44,
                    ),
                  ),
                ),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${eval.unitText} · ${eval.sourceLabel}',
                style: AppTheme.rsMatrixStyle(fontSize: 12, color: retro.muted),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RsLapsTab extends ConsumerWidget {
  const _RsLapsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final track = ref.watch(trackMapTelemetryProvider);
    final trackNotifier = ref.read(trackMapTelemetryProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: retro.line)),
          ),
          child: Text(
            track.isLapSessionActive
                ? l10n.pick(
                    'SESIÓN ACTIVA (${track.startStreetName}) · TOCA MARCAR VUELTA EN META',
                    'LAP SESSION ACTIVE · TAP MARK LAP AT FINISH LINE',
                  )
                : l10n.pick(
                    'INICIA LA SESIÓN Y MARCA CADA VUELTA MANUAL O POR META GPS.',
                    'START SESSION AND MARK EACH FINISH-LINE CROSSING.',
                  ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.rsMatrixStyle(fontSize: 13.5, color: retro.ink),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 65,
                child: RsHoldableReadingCard(
                  slotId: 'lap_main',
                  defaultMetric: RsMetricId.lapCurrent,
                  padding: const EdgeInsets.all(14),
                  builder: (_, r, metric, eval) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        metric.localizedLabel(l10n).toUpperCase(),
                        style:
                            AppTheme.rsMatrixStyle(fontSize: 17, color: r.ink),
                      ),
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              eval.valueText,
                              style: rsReadingTextStyle(r, fontSize: 68),
                            ),
                          ),
                        ),
                      ),
                      Text(
                        l10n.pick('MINUTOS : SEGUNDOS', 'MINUTES : SECONDS'),
                        style: AppTheme.rsMatrixStyle(
                          fontSize: 14,
                          color: r.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 35,
                child: Column(
                  children: [
                    Expanded(
                      child: RsHoldableReadingCard(
                        slotId: 'lap_last',
                        defaultMetric: RsMetricId.lapLast,
                        builder: (_, r, metric, eval) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              metric.localizedLabel(l10n).toUpperCase(),
                              style: AppTheme.rsMatrixStyle(
                                fontSize: 15,
                                color: r.ink,
                              ),
                            ),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    eval.valueText,
                                    style: rsReadingTextStyle(r, fontSize: 34),
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              '${track.completedLaps.length} ${l10n.pick('VUELTAS', 'LAPS')}',
                              style: AppTheme.rsMatrixStyle(
                                fontSize: 12,
                                color: r.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: RsHoldableReadingCard(
                        slotId: 'lap_best',
                        defaultMetric: RsMetricId.lapBest,
                        builder: (_, r, metric, eval) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              metric.localizedLabel(l10n).toUpperCase(),
                              style: AppTheme.rsMatrixStyle(
                                fontSize: 15,
                                color: r.ink,
                              ),
                            ),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    eval.valueText,
                                    style: rsReadingTextStyle(r, fontSize: 34),
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              track.startFinishPoint != null
                                  ? l10n.pick(
                                      'META GPS FIJADA',
                                      'GPS FINISH SET',
                                    )
                                  : l10n.pick('CRONO MANUAL', 'MANUAL TIMER'),
                              style: AppTheme.rsMatrixStyle(
                                fontSize: 12,
                                color: r.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 56,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('INICIAR', 'START LAPS'),
                  fontSize: 17,
                  onPressed: track.isLapSessionActive
                      ? null
                      : trackNotifier.setStartFinishPointAtCurrentLocation,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('MARCAR VUELTA', 'MARK LAP'),
                  fontSize: 17,
                  emphasizedBorder: true,
                  onPressed: track.isLapSessionActive
                      ? trackNotifier.recordManualLapMarker
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('DETENER', 'STOP LAPS'),
                  fontSize: 17,
                  onPressed: track.isLapSessionActive
                      ? trackNotifier.stopLapSession
                      : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Vista paginada de Vehículo (instrumentos 3x2 con hold de 3s y trip-graph) accesible desde el modo R.S. Monitor.
class RsVehicleInstrumentsPager extends ConsumerStatefulWidget {
  const RsVehicleInstrumentsPager({super.key});

  @override
  ConsumerState<RsVehicleInstrumentsPager> createState() =>
      _RsVehicleInstrumentsPagerState();
}

class _RsVehicleInstrumentsPagerState
    extends ConsumerState<RsVehicleInstrumentsPager> {
  static const List<List<RsMetricId>> _pages = <List<RsMetricId>>[
    <RsMetricId>[
      RsMetricId.speedKmh,
      RsMetricId.rpm,
      RsMetricId.coolantTempC,
      RsMetricId.intakeAirTempC,
      RsMetricId.throttleTps,
      RsMetricId.engineLoad,
    ],
    <RsMetricId>[
      RsMetricId.intakeMapKpa,
      RsMetricId.timingAdvance,
      RsMetricId.batteryVolts,
      RsMetricId.gear,
      RsMetricId.forwardG,
      RsMetricId.lateralG,
    ],
  ];

  int _pageIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final fields = _pages[_pageIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.pick(
                  'INSTRUMENTOS ECU (${_pageIndex + 1} / ${_pages.length}) · MANTÉN 3S PARA CAMBIAR',
                  'VEHICLE INSTRUMENTS (${_pageIndex + 1} / ${_pages.length}) · HOLD 3S TO SWAP',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.rsMatrixStyle(fontSize: 13.5, color: retro.ink),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 48,
              height: 40,
              child: RsActionButton(
                label: '←',
                fontSize: 18,
                padding: EdgeInsets.zero,
                onPressed:
                    _pageIndex > 0 ? () => setState(() => _pageIndex--) : null,
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 48,
              height: 40,
              child: RsActionButton(
                label: '→',
                fontSize: 18,
                padding: EdgeInsets.zero,
                onPressed: _pageIndex < _pages.length - 1
                    ? () => setState(() => _pageIndex++)
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 620 ? 3 : 2;
              final rows = (fields.length / cols).ceil();
              return Column(
                children: List<Widget>.generate(rows, (rIdx) {
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: rIdx == rows - 1 ? 0 : 8,
                      ),
                      child: Row(
                        children: List<Widget>.generate(cols, (cIdx) {
                          final idx = rIdx * cols + cIdx;
                          if (idx >= fields.length) {
                            return const Expanded(child: SizedBox.shrink());
                          }
                          final defMetric = fields[idx];
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: cIdx == cols - 1 ? 0 : 8,
                              ),
                              child: RsHoldableReadingCard(
                                slotId: 'veh_p${_pageIndex}_$idx',
                                defaultMetric: defMetric,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                builder: (_, r, metric, eval) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        metric
                                            .localizedLabel(l10n)
                                            .toUpperCase(),
                                        style: AppTheme.rsMatrixStyle(
                                          fontSize: 14,
                                          color: r.ink,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.baseline,
                                            textBaseline:
                                                TextBaseline.alphabetic,
                                            children: [
                                              Text(
                                                eval.valueText,
                                                style: rsReadingTextStyle(
                                                  r,
                                                  fontSize: 40,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                eval.unitText,
                                                style: AppTheme.rsMatrixStyle(
                                                  fontSize: 13,
                                                  color: r.ink,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    RsHorizontalBarGauge(
                                      value: eval.numericValue,
                                      minScale: metric.minScale,
                                      maxScale: metric.maxScale,
                                      tripAverage: eval.tripAverage,
                                      tripPeak: eval.tripPeak,
                                      available: eval.available,
                                      height: 14,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
        ),
      ],
    );
  }
}
