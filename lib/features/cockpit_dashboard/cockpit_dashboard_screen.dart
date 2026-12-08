import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../app_update/widgets/app_update_widgets.dart';
import '../cloud_sync_fcm/blackbox_hub_screen.dart';
import '../cloud_sync_fcm/blackbox_realtime_service.dart';
import '../map_track/track_map_screen.dart';
import '../multimedia/multimedia_hub_screen.dart';
import '../settings/providers/app_settings_provider.dart';
import '../settings/screens/settings_hub_screen.dart';
import '../telemetry/models/obd_telemetry_frame.dart';
import '../telemetry/providers/telemetry_providers.dart';
import '../telemetry/services/elm327_service.dart';
import '../telemetry/widgets/engine_mini_gauges_widget.dart';
import '../telemetry/widgets/renault_sport_tachometer_widget.dart';
import '../vehicle_garage/providers/vehicle_garage_providers.dart';
import '../vehicle_garage/screens/vehicle_garage_screen.dart';
import 'widgets/cabin_apps_drawer_sheet.dart';
import 'widgets/cockpit_modular_cards.dart';
import 'widgets/dtc_diagnostic_sheet.dart';
import 'widgets/launcher_dock_widget.dart';

/// Página activa dentro de la tarjeta deslizable de Cockpit:
/// - `rpmOnly`: 100% ancho de banda K-Line al tacómetro de RPM.
/// - `engineGauges`: 0% carga de RPM; 100% a mini-gauges de parámetros F4R.
enum CockpitClusterPage {
  rpmOnly,
  engineGauges,
}

class CockpitClusterPageNotifier extends Notifier<CockpitClusterPage> {
  @override
  CockpitClusterPage build() => CockpitClusterPage.rpmOnly;

  void selectPage(CockpitClusterPage page) => state = page;
}

final cockpitClusterPageProvider =
    NotifierProvider<CockpitClusterPageNotifier, CockpitClusterPage>(
  CockpitClusterPageNotifier.new,
);

final cockpitPageControllerProvider =
    Provider.autoDispose<PageController>((ref) {
  final initialPage =
      ref.read(cockpitClusterPageProvider) == CockpitClusterPage.rpmOnly
          ? 0
          : 1;
  final controller = PageController(initialPage: initialPage);
  ref.onDispose(controller.dispose);
  return controller;
});

/// Sincroniza el perfil de sondeo K-Line con la vista activa para liberar ancho de banda Bluetooth.
final obdPollingProfileSyncProvider = Provider<void>((ref) {
  final activeTab = ref.watch(cockpitTabProvider);
  final clusterPage = ref.watch(cockpitClusterPageProvider);
  final obdNotifier = ref.read(obdConnectionModeProvider.notifier);

  final ObdPollingProfile nextProfile;
  if (activeTab == CockpitSectionTab.cockpitHud) {
    nextProfile = clusterPage == CockpitClusterPage.rpmOnly
        ? ObdPollingProfile.rpmOnly
        : ObdPollingProfile.engineParameters;
  } else {
    nextProfile = ObdPollingProfile.backgroundMinimal;
  }

  Future.microtask(() {
    obdNotifier.updatePollingProfile(
      nextProfile,
      includeExtendedPids: true,
    );
  });
});

/// Pantalla Principal de **RS Digital Cockpit**.
/// Sin barra superior: todo el control de navegación reside en la barra inferior y
/// los medidores reciben telemetría de forma aislada para evitar rebuilds globales.
class CockpitDashboardScreen extends ConsumerWidget {
  const CockpitDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(cockpitTabProvider);
    ref.watch(blackboxRealtimeProvider);
    ref.watch(obdPollingProfileSyncProvider);
    ref.watch(appSettingsProvider.select((s) => s.hardwareProfile.loaded));

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isLandscapeWide =
                constraints.maxWidth >= 800 && constraints.maxHeight >= 460;

            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isLandscapeWide ? 14 : 10,
                vertical: 8,
              ),
              child: Column(
                children: [
                  const AppUpdateAvailableBanner(),

                  // Contenido Principal Responsivo (sin barra superior)
                  Expanded(
                    child: switch (activeTab) {
                      CockpitSectionTab.cockpitHud => isLandscapeWide
                          ? const _LandscapeModularCockpitView()
                          : const _CompactModularCockpitView(),
                      CockpitSectionTab.multimediaHub =>
                        const MultimediaHubScreen(),
                      CockpitSectionTab.blackboxCloud =>
                        const BlackboxHubScreen(),
                      CockpitSectionTab.trackMapGps => const TrackMapScreen(
                          isMiniLiveMap: false,
                        ),
                      CockpitSectionTab.digitalGarage =>
                        const VehicleGarageScreen(),
                      CockpitSectionTab.ecuDiagnostics =>
                        const DtcDiagnosticSheet(),
                      CockpitSectionTab.settingsHub =>
                        const SettingsHubScreen(),
                    },
                  ),
                  const SizedBox(height: 8),

                  // Dock Inferior Unificado
                  LauncherDockWidget(
                    onOpenAppsDrawer: () => showCabinAppsDrawerSheet(context),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Vista horizontal: Cluster principal + 0, 1 o 2 tarjetas modulares configurables.
class _LandscapeModularCockpitView extends ConsumerWidget {
  const _LandscapeModularCockpitView();

  void _switchClusterToGauges(WidgetRef ref) {
    ref
        .read(cockpitClusterPageProvider.notifier)
        .selectPage(CockpitClusterPage.engineGauges);
    final ctrl = ref.read(cockpitPageControllerProvider);
    if (ctrl.hasClients) {
      ctrl.animateToPage(
        1,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(
      appSettingsProvider.select((s) => s.cockpitLayout),
    );
    final sideCards = layout.activeSideCards;

    if (sideCards.isEmpty) {
      return const _SwipeableTelemetryClusterCard();
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(
          flex: 8,
          child: _SwipeableTelemetryClusterCard(),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 3,
          child: sideCards.length == 1
              ? CockpitModularCardSlot(
                  cardType: sideCards.first,
                  onOpenAllApps: () => showCabinAppsDrawerSheet(context),
                  onSwitchToEngineGauges: () => _switchClusterToGauges(ref),
                )
              : Column(
                  children: [
                    Expanded(
                      flex: 5,
                      child: CockpitModularCardSlot(
                        cardType: sideCards[0],
                        onOpenAllApps: () => showCabinAppsDrawerSheet(context),
                        onSwitchToEngineGauges: () =>
                            _switchClusterToGauges(ref),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      flex: 5,
                      child: CockpitModularCardSlot(
                        cardType: sideCards[1],
                        onOpenAllApps: () => showCabinAppsDrawerSheet(context),
                        onSwitchToEngineGauges: () =>
                            _switchClusterToGauges(ref),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Vista vertical / compacta: Cluster deslizable + tarjetas modulares activas.
class _CompactModularCockpitView extends ConsumerWidget {
  const _CompactModularCockpitView();

  void _switchClusterToGauges(WidgetRef ref) {
    ref
        .read(cockpitClusterPageProvider.notifier)
        .selectPage(CockpitClusterPage.engineGauges);
    final ctrl = ref.read(cockpitPageControllerProvider);
    if (ctrl.hasClients) {
      ctrl.animateToPage(
        1,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(
      appSettingsProvider.select((s) => s.cockpitLayout),
    );
    final sideCards = layout.activeSideCards;
    final screenH = MediaQuery.sizeOf(context).height;
    final screenW = MediaQuery.sizeOf(context).width;
    final clusterHeight = sideCards.isEmpty
        ? (screenH - 120.0).clamp(360.0, 560.0)
        : (screenW * 1.02).clamp(350.0, 440.0);

    return SingleChildScrollView(
      child: Column(
        children: [
          SizedBox(
            height: clusterHeight,
            child: const _SwipeableTelemetryClusterCard(),
          ),
          for (final card in sideCards) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 235,
              child: CockpitModularCardSlot(
                cardType: card,
                onOpenAllApps: () => showCabinAppsDrawerSheet(context),
                onSwitchToEngineGauges: () => _switchClusterToGauges(ref),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tarjeta ampliada y deslizable del Cockpit:
/// - Página 0: Tacómetro 100% RPM (`010C1`), liberando carga Bluetooth.
/// - Página 1: Mini-gauges radiales de parámetros del motor F4R (0% carga de RPM).
class _SwipeableTelemetryClusterCard extends ConsumerWidget {
  const _SwipeableTelemetryClusterCard();

  void _goToPage(WidgetRef ref, CockpitClusterPage target) {
    ref.read(cockpitClusterPageProvider.notifier).selectPage(target);
    final controller = ref.read(cockpitPageControllerProvider);
    if (controller.hasClients) {
      controller.animateToPage(
        target == CockpitClusterPage.rpmOnly ? 0 : 1,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activePage = ref.watch(cockpitClusterPageProvider);
    final pageController = ref.watch(cockpitPageControllerProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRpmPage = activePage == CockpitClusterPage.rpmOnly;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          children: [
            // Barra de modo deslizable + badges aislados + editor de tarjetas
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ClusterModePill(
                          label: 'TACÓMETRO RPM',
                          icon: Icons.speed_rounded,
                          selected: isRpmPage,
                          primary: primary,
                          isDark: isDark,
                          onTap: () =>
                              _goToPage(ref, CockpitClusterPage.rpmOnly),
                        ),
                        const SizedBox(width: 6),
                        _ClusterModePill(
                          label: 'PARÁMETROS F4R',
                          icon: Icons.tune_rounded,
                          selected: !isRpmPage,
                          primary: primary,
                          isDark: isDark,
                          onTap: () =>
                              _goToPage(ref, CockpitClusterPage.engineGauges),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const _SimulatorTempQuickChip(),
                const _ClusterHzBadge(),
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Personalizar tarjetas del Cockpit',
                  child: InkWell(
                    onTap: () => showCockpitLayoutCustomizerSheet(context),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Icon(
                        Icons.dashboard_customize_rounded,
                        size: 16,
                        color: primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PageDot(active: isRpmPage, primary: primary),
                    const SizedBox(width: 4),
                    _PageDot(active: !isRpmPage, primary: primary),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Contenido deslizable con escucha aislada de telemetría
            Expanded(
              child: PageView(
                controller: pageController,
                onPageChanged: (index) {
                  ref.read(cockpitClusterPageProvider.notifier).selectPage(
                        index == 0
                            ? CockpitClusterPage.rpmOnly
                            : CockpitClusterPage.engineGauges,
                      );
                },
                children: const [
                  _LiveTachometerHost(),
                  _LiveEngineGaugesHost(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveTachometerHost extends ConsumerWidget {
  const _LiveTachometerHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final frame = ref.watch(obdTelemetryStreamProvider).valueOrNull ??
        ObdTelemetryFrame.initial(isSimulator: false);
    return RenaultSportTachometerWidget(
      frame: frame,
      rpmOnlyMode: true,
    );
  }
}

class _LiveEngineGaugesHost extends ConsumerWidget {
  const _LiveEngineGaugesHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final frame = ref.watch(obdTelemetryStreamProvider).valueOrNull ??
        ObdTelemetryFrame.initial(isSimulator: false);
    return EngineMiniGaugesWidget(frame: frame);
  }
}

class _ClusterHzBadge extends ConsumerWidget {
  const _ClusterHzBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kLineHz = ref.watch(
      obdTelemetryStreamProvider.select((s) => s.valueOrNull?.kLineHz ?? 0),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (kLineHz > 0 ? RenaultSportPalette.oemShiftGreen : Colors.grey)
            .withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: (kLineHz > 0 ? RenaultSportPalette.oemShiftGreen : Colors.grey)
              .withValues(alpha: 0.6),
        ),
      ),
      child: Text(
        '$kLineHz Hz',
        style: AppTheme.telemetryNumericStyle(
          fontSize: 10.5,
          color: kLineHz > 0 ? RenaultSportPalette.oemShiftGreen : Colors.grey,
        ),
      ),
    );
  }
}

class _SimulatorTempQuickChip extends ConsumerWidget {
  const _SimulatorTempQuickChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSim = ref.watch(
      obdConnectionModeProvider.select(
        (s) => s.ecuEnabled && s.mode == ObdConnectionMode.trackSimulator,
      ),
    );
    if (!isSim) return const SizedBox.shrink();

    final coolantTempC = ref.watch(
      obdTelemetryStreamProvider.select((s) => s.valueOrNull?.coolantTempC),
    );
    if (coolantTempC == null) return const SizedBox.shrink();

    final coldThreshold = ref.watch(
      vehicleGarageProvider.select((s) => s.engineConfig.coldTempThresholdC),
    );
    final isCold = coolantTempC < coldThreshold;
    final chipColor = isCold
        ? RenaultSportPalette.coldEngineAmber
        : RenaultSportPalette.oemShiftGreen;

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: ref
            .read(obdConnectionModeProvider.notifier)
            .toggleSimulatorEngineWarmth,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: chipColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: chipColor),
          ),
          child: Text(
            '${coolantTempC.toStringAsFixed(0)}°C',
            style: AppTheme.telemetryNumericStyle(
              fontSize: 10.5,
              color: chipColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _ClusterModePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color primary;
  final bool isDark;
  final VoidCallback onTap;

  const _ClusterModePill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.primary,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected
        ? (isDark ? Colors.black : Colors.white)
        : (isDark ? Colors.white70 : const Color(0xFF334155));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color:
                selected ? primary : (isDark ? Colors.white24 : Colors.black12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: AppTheme.renaultSportHeaderStyle(
                fontSize: 11,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageDot extends StatelessWidget {
  final bool active;
  final Color primary;

  const _PageDot({
    required this.active,
    required this.primary,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: active ? 14 : 6,
      height: 6,
      decoration: BoxDecoration(
        color: active ? primary : Colors.white24,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}
