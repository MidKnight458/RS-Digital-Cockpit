import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/launcher/car_launcher_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../android_auto/widgets/aa_animated_tbt_widget.dart';
import '../../cloud_sync_fcm/fcm_notification_service.dart';
import '../../map_track/track_map_screen.dart';
import '../../multimedia/multimedia_hub_screen.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../../settings/models/app_settings_models.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../telemetry/models/obd_telemetry_frame.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/providers/vehicle_speed_provider.dart';
import '../../telemetry/widgets/g_force_ball_widget.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import 'launcher_dock_widget.dart';

/// Renderiza una ranura modular en la columna lateral (o inferior) del Cockpit.
class CockpitModularCardSlot extends StatelessWidget {
  final CockpitCardType cardType;
  final VoidCallback? onOpenAllApps;
  final VoidCallback? onSwitchToEngineGauges;

  const CockpitModularCardSlot({
    super.key,
    required this.cardType,
    this.onOpenAllApps,
    this.onSwitchToEngineGauges,
  });

  @override
  Widget build(BuildContext context) {
    return switch (cardType) {
      CockpitCardType.gForce => GForceBallWidget(
          onRequestChangeCard: () => showCockpitLayoutCustomizerSheet(context),
        ),
      CockpitCardType.miniMap => const TrackMapScreen(isMiniLiveMap: true),
      CockpitCardType.turnByTurn => CockpitTurnByTurnCard(
          onRequestChangeCard: () => showCockpitLayoutCustomizerSheet(context),
        ),
      CockpitCardType.mediaControl => const CockpitMediaMiniCard(),
      CockpitCardType.obdLiveMetrics => CockpitObdMetricsCard(
          onOpenEngineGauges: onSwitchToEngineGauges,
        ),
      CockpitCardType.tripSession => const CockpitTripClockCard(),
      CockpitCardType.quickApps => CockpitQuickAppsCard(
          onOpenAllApps: onOpenAllApps,
        ),
      CockpitCardType.none => const SizedBox.shrink(),
    };
  }
}

/// Abre la hoja rápida para quitar, reemplazar o intercambiar tarjetas del Cockpit.
Future<void> showCockpitLayoutCustomizerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) {
      return SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          minChildSize: 0.50,
          maxChildSize: 0.94,
          builder: (_, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: const CockpitLayoutEditorPanel(showDragHandle: true),
            );
          },
        ),
      );
    },
  );
}

/// Panel reutilizable (tanto en Modal rápido como en Ajustes -> Tarjetas del Cockpit).
class CockpitLayoutEditorPanel extends ConsumerWidget {
  final bool showDragHandle;

  const CockpitLayoutEditorPanel({
    super.key,
    this.showDragHandle = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final layout = settings.cockpitLayout;
    final hw = settings.hardwareProfile;
    final isRetroRs = ref.watch(cockpitUiStyleProvider).isRetroRs;
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDragHandle) ...[
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.pick('TARJETAS DEL COCKPIT', 'COCKPIT CARDS'),
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 16,
                    color: primary,
                  ),
                ),
                Text(
                  l10n.pick(
                    'Quita, reemplaza o intercambia los paneles que acompañan al tacómetro.',
                    'Remove, replace or swap the panels displayed beside the tachometer.',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
            OutlinedButton.icon(
              onPressed: notifier.swapSideCards,
              icon: const Icon(Icons.swap_vert_rounded, size: 18),
              label: Text(l10n.pick('INTERCAMBIAR', 'SWAP')),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (isRetroRs) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: primary.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Icon(Icons.touch_app_rounded, size: 16, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.pick(
                      'En R.S. Monitor, mantén presionada cualquier lectura durante 3 segundos para cambiarla.',
                      'In R.S. Monitor, press and hold any readout for 3 seconds to change it.',
                    ),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (hw.loaded)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: (hw.hasAccelerometer
                      ? RenaultSportPalette.shiftGreen(context)
                      : RenaultSportPalette.coldEngineAmber)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (hw.hasAccelerometer
                        ? RenaultSportPalette.shiftGreen(context)
                        : RenaultSportPalette.coldEngineAmber)
                    .withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  hw.hasAccelerometer
                      ? Icons.sensors_rounded
                      : Icons.sensors_off_rounded,
                  size: 16,
                  color: hw.hasAccelerometer
                      ? RenaultSportPalette.shiftGreen(context)
                      : RenaultSportPalette.coldEngineAmber,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${l10n.pick('Acelerómetro', 'Accelerometer')}: ${hw.hasAccelerometer ? l10n.pick('Detectado', 'Detected') : l10n.pick('No disponible', 'Unavailable')} • '
                    '${l10n.pick('Giroscopio', 'Gyroscope')}: ${hw.hasGyroscope ? l10n.pick('Detectado', 'Detected') : l10n.pick('No disponible', 'Unavailable')}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          l10n.pick('CONFIGURACIONES RÁPIDAS', 'QUICK PRESETS'),
          style: AppTheme.renaultSportHeaderStyle(
            fontSize: 12.5,
            color: primary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _PresetActionChip(
              label: l10n.pick(
                'Pantalla Sin IMU (Música + Viaje)',
                'No-IMU Head Unit (Media + Trip)',
              ),
              selected: layout == CockpitLayoutConfig.headUnitNoImu,
              primary: primary,
              isDark: isDark,
              onTap: () => notifier
                  .applyCockpitPreset(CockpitLayoutConfig.headUnitNoImu),
            ),
            _PresetActionChip(
              label: l10n.pick(
                'Solo Tacómetro (Máximo FPS)',
                'Tachometer Only (Max FPS)',
              ),
              selected: layout == CockpitLayoutConfig.maxPerformanceFullCluster,
              primary: primary,
              isDark: isDark,
              onTap: () => notifier.applyCockpitPreset(
                CockpitLayoutConfig.maxPerformanceFullCluster,
              ),
            ),
            _PresetActionChip(
              label: l10n.pick('Navegación + Música', 'Navigation + Media'),
              selected: layout == CockpitLayoutConfig.navigationMedia,
              primary: primary,
              isDark: isDark,
              onTap: () => notifier.applyCockpitPreset(
                CockpitLayoutConfig.navigationMedia,
              ),
            ),
            _PresetActionChip(
              label: l10n.pick('Turn-by-Turn + Música', 'Turn-by-Turn + Media'),
              selected: layout == CockpitLayoutConfig.turnByTurnMedia,
              primary: primary,
              isDark: isDark,
              onTap: () => notifier.applyCockpitPreset(
                CockpitLayoutConfig.turnByTurnMedia,
              ),
            ),
            _PresetActionChip(
              label: l10n.pick(
                'Telemetría Motor + Viaje',
                'Engine Telemetry + Trip',
              ),
              selected: layout == CockpitLayoutConfig.telemetryFocus,
              primary: primary,
              isDark: isDark,
              onTap: () => notifier
                  .applyCockpitPreset(CockpitLayoutConfig.telemetryFocus),
            ),
            _PresetActionChip(
              label: l10n.pick(
                'RS Clásico (G-Force + Mapa)',
                'Classic RS (G-Force + Map)',
              ),
              selected: layout == CockpitLayoutConfig.classicRs,
              primary: primary,
              isDark: isDark,
              onTap: () =>
                  notifier.applyCockpitPreset(CockpitLayoutConfig.classicRs),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _SlotSelectorCard(
          slotLabel: l10n.pick('PANEL 1 (SUPERIOR)', 'SLOT 1 (TOP)'),
          selectedType: layout.topSideCard,
          hasImuSensors: hw.hasAccelerometer,
          onSelect: notifier.setTopSideCard,
        ),
        const SizedBox(height: 10),
        _SlotSelectorCard(
          slotLabel: l10n.pick('PANEL 2 (INFERIOR)', 'SLOT 2 (BOTTOM)'),
          selectedType: layout.bottomSideCard,
          hasImuSensors: hw.hasAccelerometer,
          onSelect: notifier.setBottomSideCard,
        ),
      ],
    );
  }
}

class _PresetActionChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color primary;
  final bool isDark;
  final VoidCallback onTap;

  const _PresetActionChip({
    required this.label,
    required this.selected,
    required this.primary,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    return ChoiceChip(
      key: ValueKey<String>('preset_chip_$label'),
      selected: selected,
      showCheckmark: false,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: retro != null
                  ? (selected ? retro.inverseFg : retro.ink)
                  : null,
            ),
          ),
          if (selected) ...[
            const SizedBox(width: 5),
            Icon(
              Icons.check_rounded,
              size: 14,
              color: retro != null ? retro.inverseFg : primary,
            ),
          ],
        ],
      ),
      selectedColor:
          retro != null ? retro.inverseBg : primary.withValues(alpha: 0.22),
      side: BorderSide(
        color: retro != null
            ? (selected ? retro.ink : retro.line)
            : (selected ? primary : (isDark ? Colors.white24 : Colors.black26)),
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _SlotSelectorCard extends StatelessWidget {
  final String slotLabel;
  final CockpitCardType selectedType;
  final bool hasImuSensors;
  final ValueChanged<CockpitCardType> onSelect;

  const _SlotSelectorCard({
    required this.slotLabel,
    required this.selectedType,
    required this.hasImuSensors,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(selectedType.icon, size: 18, color: primary),
                const SizedBox(width: 8),
                Text(
                  slotLabel,
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 13,
                    color: primary,
                  ),
                ),
                const Spacer(),
                Text(
                  selectedType.localizedLabel(l10n),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CockpitCardType.values.map((card) {
                final selected = card == selectedType;
                final retro = RsRetroPalette.maybeOf(context);
                final warnNoImu = card.requiresImu && !hasImuSensors;
                final labelText = card.localizedLabel(l10n);
                final accentGold = RenaultSportPalette.accentGold(context);
                return ChoiceChip(
                  key: ValueKey<String>('slot_${slotLabel}_${card.id}'),
                  selected: selected,
                  showCheckmark: false,
                  avatar: Icon(
                    card.icon,
                    size: 16,
                    color: retro != null
                        ? (selected ? retro.inverseFg : retro.ink)
                        : (warnNoImu
                            ? accentGold
                            : (selected ? primary : null)),
                  ),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        warnNoImu
                            ? '$labelText (${l10n.pick('Sin IMU', 'No IMU')})'
                            : labelText,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: retro != null
                              ? (selected ? retro.inverseFg : retro.ink)
                              : null,
                        ),
                      ),
                      if (selected) ...[
                        const SizedBox(width: 5),
                        Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: retro != null ? retro.inverseFg : primary,
                        ),
                      ],
                    ],
                  ),
                  selectedColor: retro != null
                      ? retro.inverseBg
                      : primary.withValues(alpha: 0.22),
                  side: BorderSide(
                    color: retro != null
                        ? (selected ? retro.ink : retro.line)
                        : (selected
                            ? primary
                            : (warnNoImu
                                ? accentGold.withValues(alpha: 0.55)
                                : (isDark ? Colors.white24 : Colors.black26))),
                  ),
                  onSelected: (_) => onSelect(card),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Text(
              selectedType.localizedDescription(l10n),
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta compacta de Control Multimedia en vivo dentro del Cockpit.
class CockpitMediaMiniCard extends ConsumerWidget {
  const CockpitMediaMiniCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final media = ref.watch(multimediaHubProvider);
    final notifier = ref.read(multimediaHubProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final pctInt = (media.volumePercent * 100).round();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(Icons.headphones_rounded, size: 16, color: primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    media.sourceAppName.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 11.5,
                      color: primary,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => ref
                      .read(cockpitTabProvider.notifier)
                      .selectTab(CockpitSectionTab.multimediaHub),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      Icons.open_in_full_rounded,
                      size: 15,
                      color: primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 46,
                    height: 46,
                    color: primary.withValues(alpha: 0.14),
                    child: media.albumArtBytes != null
                        ? Image.memory(
                            media.albumArtBytes!,
                            cacheWidth: 96,
                            cacheHeight: 96,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          )
                        : Icon(
                            media.isPlaying
                                ? Icons.music_note_rounded
                                : Icons.album_rounded,
                            color: primary,
                            size: 24,
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        media.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        media.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: RenaultSportPalette.subtleText(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: l10n.pick('Anterior', 'Previous'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      notifier.sendMediaTransportCommand('previous'),
                  icon: const Icon(Icons.skip_previous_rounded, size: 24),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: const EdgeInsets.all(10),
                    minimumSize: const Size(42, 42),
                  ),
                  onPressed: () =>
                      notifier.sendMediaTransportCommand('play_pause'),
                  child: Icon(
                    media.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 24,
                  ),
                ),
                IconButton(
                  tooltip: l10n.pick('Siguiente', 'Next'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => notifier.sendMediaTransportCommand('next'),
                  icon: const Icon(Icons.skip_next_rounded, size: 24),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                InkWell(
                  onTap: notifier.toggleAttenuation,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: media.isAttenuated
                          ? RenaultSportPalette.siriusLiquidYellow
                          : RenaultSportPalette.accentGold(context)
                              .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: media.isAttenuated
                            ? RenaultSportPalette.siriusLiquidYellow
                            : RenaultSportPalette.accentGold(context),
                      ),
                    ),
                    child: Text(
                      'ATT',
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 10,
                        color: media.isAttenuated
                            ? Colors.black
                            : RenaultSportPalette.accentGold(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: l10n.pick('Bajar volumen', 'Volume down'),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  onPressed: () => notifier.adjustVolumeStep(-1),
                  icon: const Icon(Icons.volume_down_rounded, size: 20),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      media.isHeadUnitVolume || media.isVolumeFixed
                          ? 'VOL MCU'
                          : '$pctInt%',
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 11.5,
                        color: primary,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.pick('Subir volumen', 'Volume up'),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  onPressed: () => notifier.adjustVolumeStep(1),
                  icon: const Icon(Icons.volume_up_rounded, size: 20),
                ),
                if (media.isHeadUnitVolume || media.isVolumeFixed)
                  IconButton(
                    tooltip: l10n.pick(
                      'Panel de volumen del sistema',
                      'System volume panel',
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 30,
                      minHeight: 30,
                    ),
                    onPressed: notifier.openSystemVolumePanel,
                    icon: Icon(Icons.tune_rounded, size: 18, color: primary),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta compacta de Telemetría de Motor en vivo (sin indicador Hz ni requerir IMU).
class CockpitObdMetricsCard extends ConsumerWidget {
  final VoidCallback? onOpenEngineGauges;

  const CockpitObdMetricsCard({
    super.key,
    this.onOpenEngineGauges,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final telemetry = ref.watch(obdTelemetryStreamProvider).valueOrNull ??
        ObdTelemetryFrame.initial(isSimulator: false);
    final resolvedSpeed = ref.watch(resolvedVehicleSpeedProvider);
    final coldThreshold = ref.watch(
      vehicleGarageProvider.select((s) => s.engineConfig.coldTempThresholdC),
    );
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCold = telemetry.coolantTempC < coldThreshold;

    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final coolantColor = telemetry.coolantTempC >= 102.0
        ? RenaultSportPalette.revLimiterRed
        : (isCold ? RenaultSportPalette.coldEngineAmber : shiftGreen);

    return Card(
      child: InkWell(
        onTap: onOpenEngineGauges,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.sensors_rounded, size: 16, color: primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.pick('TELEMETRÍA MOTOR', 'ENGINE TELEMETRY'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 12,
                        color: primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: _MiniMetricTile(
                              label: l10n.pick('AGUA', 'COOLANT'),
                              value:
                                  '${telemetry.coolantTempC.toStringAsFixed(0)}°C',
                              color: coolantColor,
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _MiniMetricTile(
                              label: l10n.pick('BATERÍA', 'BATTERY'),
                              value:
                                  '${telemetry.batteryVolts.toStringAsFixed(1)}V',
                              color: telemetry.batteryVolts > 0 &&
                                      telemetry.batteryVolts < 11.8
                                  ? RenaultSportPalette.coldEngineAmber
                                  : RenaultSportPalette.accentCyan(context),
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: _MiniMetricTile(
                              label: 'TPS',
                              value:
                                  '${telemetry.throttleTps.toStringAsFixed(0)}%',
                              color: primary,
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _MiniMetricTile(
                              label: 'MAP',
                              value: '${telemetry.intakeMapKpa} kPa',
                              color: RenaultSportPalette.accentGold(context),
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: _MiniMetricTile(
                              label: l10n.pick('AVANCE', 'TIMING'),
                              value:
                                  '${telemetry.timingAdvance.toStringAsFixed(1)}°',
                              color: shiftGreen,
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _MiniMetricTile(
                              label: l10n.pick('VELOCIDAD', 'SPEED'),
                              value: resolvedSpeed.hasSignal
                                  ? '${resolvedSpeed.safeSpeedKmh.round()} km/h'
                                  : '--',
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool isDark;

  const _MiniMetricTile({
    required this.label,
    required this.value,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101319) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTheme.telemetryNumericStyle(
                fontSize: 14,
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de Viaje, Reloj Digital Automotriz y Picos de Sesión.
class CockpitTripClockCard extends ConsumerStatefulWidget {
  const CockpitTripClockCard({super.key});

  @override
  ConsumerState<CockpitTripClockCard> createState() =>
      _CockpitTripClockCardState();
}

class _CockpitTripClockCardState extends ConsumerState<CockpitTripClockCard> {
  late Timer _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final next = DateTime.now();
      if (mounted && (next.minute != _now.minute || next.hour != _now.hour)) {
        setState(() => _now = next);
      }
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stats = ref.watch(telemetrySessionStatsProvider);
    final sessionKm = ref.watch(
      fcmTopicsProvider.select((s) => s.sessionDistanceKm),
    );
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final dd = _now.day.toString().padLeft(2, '0');
    final mo = _now.month.toString().padLeft(2, '0');

    return Card(
      child: InkWell(
        onTap: () => ref
            .read(cockpitTabProvider.notifier)
            .selectTab(CockpitSectionTab.blackboxCloud),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.pick('VIAJE Y PICOS', 'TRIP & PEAKS'),
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 12,
                      color: primary,
                    ),
                  ),
                  Text(
                    '$dd/$mo/${_now.year}',
                    style: AppTheme.telemetryNumericStyle(
                      fontSize: 10.5,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$hh:$mm',
                      style: AppTheme.digitalDisplayStyle(
                        fontSize: 30,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '+${sessionKm.toStringAsFixed(1)} km',
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 12.5,
                        color: RenaultSportPalette.shiftGreen(context),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _MiniMetricTile(
                      label: 'PEAK RPM',
                      value: '${stats.peakRpm.round()}',
                      color: RenaultSportPalette.accentGold(context),
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _MiniMetricTile(
                      label: l10n.pick('VEL MÁX', 'TOP SPD'),
                      value: '${stats.maxSpeedKmh} km/h',
                      color: primary,
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: _MiniMetricTile(
                      label: l10n.pick('TEMP MÁX', 'MAX TEMP'),
                      value: stats.maxCoolantTempC > 0
                          ? '${stats.maxCoolantTempC.toStringAsFixed(0)}°C'
                          : '--',
                      color: stats.maxCoolantTempC >= 102
                          ? RenaultSportPalette.revLimiterRed
                          : RenaultSportPalette.shiftGreen(context),
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _MiniMetricTile(
                      label: '0-100 KM/H',
                      value: stats.bestZeroToHundredSec != null
                          ? '${stats.bestZeroToHundredSec!.toStringAsFixed(2)}s'
                          : '--',
                      color: RenaultSportPalette.accentCyan(context),
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta de accesos rápidos directos a las apps favoritas elegidas por el usuario.
class CockpitQuickAppsCard extends ConsumerWidget {
  final VoidCallback? onOpenAllApps;

  const CockpitQuickAppsCard({
    super.key,
    this.onOpenAllApps,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final launcherState = ref.watch(cabinLauncherProvider);
    final launcherNotifier = ref.read(cabinLauncherProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final apps = launcherState.favoriteApps;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.apps_rounded, size: 16, color: primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.pick('APPS DE CABINA', 'CABIN APPS'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 12,
                      color: primary,
                    ),
                  ),
                ),
                if (onOpenAllApps != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onOpenAllApps,
                    child: Text(
                      l10n.pick('TODAS', 'ALL'),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: apps.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n.pick(
                              'Sin apps favoritas configuradas',
                              'No favorite apps configured',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                          if (onOpenAllApps != null) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: onOpenAllApps,
                              icon: const Icon(Icons.star_rounded, size: 16),
                              label: Text(
                                l10n.pick('ELEGIR APPS', 'CHOOSE APPS'),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : Scrollbar(
                      child: GridView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1.55,
                        ),
                        itemCount: apps.length,
                        itemBuilder: (context, index) {
                          final app = apps[index];
                          final tint = app.fallbackColor ?? primary;
                          return InkWell(
                            onTap: () {
                              TactileSoundHook.playTap();
                              launcherNotifier.launchApp(app);
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF101319)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: tint.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  if (app.iconBytes != null &&
                                      app.iconBytes!.isNotEmpty)
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Image.memory(
                                        app.iconBytes!,
                                        width: 24,
                                        height: 24,
                                        cacheWidth: 64,
                                        cacheHeight: 64,
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  else
                                    Icon(
                                      app.fallbackIcon ?? Icons.apps_rounded,
                                      size: 20,
                                      color: tint,
                                    ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      app.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta modular de navegación **Turn-by-Turn** animada para la columna lateral del Cockpit.
class CockpitTurnByTurnCard extends StatelessWidget {
  final VoidCallback? onRequestChangeCard;

  const CockpitTurnByTurnCard({
    super.key,
    this.onRequestChangeCard,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.turn_right_rounded, size: 17, color: primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'TURN-BY-TURN',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 12.5,
                      color: primary,
                    ),
                  ),
                ),
                if (onRequestChangeCard != null)
                  Tooltip(
                    message: l10n.pick(
                      'Cambiar tarjeta (Mapa, G-Force, TBT...)',
                      'Swap card (Map, G-Force, TBT...)',
                    ),
                    child: InkWell(
                      key: const ValueKey<String>('cockpit_tbt_swap_button'),
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        TactileSoundHook.playTap();
                        onRequestChangeCard!();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.swap_horiz_rounded,
                          size: 17,
                          color: primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            const Expanded(
              child: AaAnimatedTurnByTurnView(
                compact: true,
                showOpenHeadunitButton: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
