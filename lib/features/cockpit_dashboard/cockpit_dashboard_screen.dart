import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../android_auto/providers/open_headunit_provider.dart';
import '../android_auto/screens/android_auto_hub_screen.dart';
import '../android_auto/widgets/aa_call_overlay_banner.dart';
import '../android_auto/widgets/aa_turn_by_turn_banner.dart';
import '../app_update/widgets/app_update_widgets.dart';
import '../cloud_sync_fcm/blackbox_hub_screen.dart';
import '../cloud_sync_fcm/blackbox_realtime_service.dart';
import '../map_track/track_map_screen.dart';
import '../multimedia/multimedia_hub_screen.dart';
import '../multimedia/speed_auto_volume_provider.dart';
import '../rs_monitor/providers/rs_driving_eco_provider.dart';
import '../rs_monitor/providers/rs_readout_slots_provider.dart';
import '../rs_monitor/providers/rs_trip_session_provider.dart';
import '../rs_monitor/screens/rs_monitor_workspace.dart';
import '../rs_monitor/services/tactile_sound_service.dart';
import '../rs_monitor/widgets/driving_eco_modern_panel.dart';
import '../rs_monitor/widgets/rs_retro_widgets.dart';
import '../settings/models/app_settings_models.dart';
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
/// - `drivingEco`: Renault Driving Eco² (izquierda).
/// - `rpmOnly`: Centro por defecto, 100% ancho de banda K-Line al tacómetro de RPM.
/// - `engineGauges`: Derecha, 0% carga de RPM; 100% a mini-gauges de parámetros del motor.
enum CockpitClusterPage {
  drivingEco,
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
  final initialPage = ref.read(cockpitClusterPageProvider).index;
  final controller = PageController(initialPage: initialPage);
  ref.onDispose(controller.dispose);
  return controller;
});

/// Controla el modo pantalla completa ocultando las barras superior e inferior.
class CockpitBarsHiddenNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setHidden(bool hidden) {
    state = hidden;
  }

  void toggle() => setHidden(!state);

  void show() => setHidden(false);
}

final cockpitBarsHiddenProvider =
    NotifierProvider<CockpitBarsHiddenNotifier, bool>(
  CockpitBarsHiddenNotifier.new,
);

/// Resuelve el perfil de sondeo K-Line diferenciando USB continuo vs coexistencia Bluetooth A2DP.
({ObdPollingProfile profile, Set<String> extraPriorityPids})
    resolveObdPollingConfig({
  required CockpitSectionTab activeTab,
  required CockpitClusterPage clusterPage,
  required CockpitUiStyle uiStyle,
  required bool isUsbTransport,
  required Map<String, RsMetricId> rsSlotOverrides,
  required CockpitLayoutConfig cockpitLayout,
  required bool galaEnabled,
  required SpeedSourceMode speedSourceMode,
}) {
  final extraPriorityPids = <String>{};
  void collectRsSlotPids() {
    for (final metric in rsSlotOverrides.values) {
      final pid = switch (metric) {
        RsMetricId.intakeMapKpa => '010B',
        RsMetricId.timingAdvance => '010E',
        RsMetricId.intakeAirTempC => '010F',
        RsMetricId.engineLoad => '0104',
        RsMetricId.coolantTempC => '0105',
        RsMetricId.batteryVolts => 'ATRV',
        RsMetricId.throttleTps => '0111',
        RsMetricId.speedKmh => '010D',
        _ => null,
      };
      if (pid != null) extraPriorityPids.add(pid);
    }
  }

  final ObdPollingProfile profile;
  if (uiStyle.isRetroRs) {
    if (isUsbTransport ||
        activeTab == CockpitSectionTab.cockpitHud ||
        activeTab == CockpitSectionTab.trackMapGps) {
      profile = ObdPollingProfile.rsMonitorFast;
      collectRsSlotPids();
    } else {
      profile = ObdPollingProfile.backgroundMinimal;
    }
  } else if (activeTab == CockpitSectionTab.cockpitHud) {
    profile = switch (clusterPage) {
      CockpitClusterPage.drivingEco => ObdPollingProfile.rsMonitorFast,
      CockpitClusterPage.rpmOnly => ObdPollingProfile.rpmOnly,
      CockpitClusterPage.engineGauges => ObdPollingProfile.engineParameters,
    };
    if (profile == ObdPollingProfile.rpmOnly) {
      if (cockpitLayout.activeSideCards
          .contains(CockpitCardType.obdLiveMetrics)) {
        extraPriorityPids.addAll(
          const <String>['0105', '0111', '010B', '010E', 'ATRV'],
        );
      }
      if (galaEnabled && speedSourceMode == SpeedSourceMode.obd) {
        extraPriorityPids.add('010D');
      }
    }
  } else if (isUsbTransport) {
    profile = ObdPollingProfile.rsMonitorFast;
  } else {
    profile = ObdPollingProfile.backgroundMinimal;
  }

  return (profile: profile, extraPriorityPids: extraPriorityPids);
}

/// Sincroniza el perfil de sondeo K-Line con la vista y transporte activo (continuo en USB, protector A2DP en BT).
final obdPollingProfileSyncProvider = Provider<void>((ref) {
  final activeTab = ref.watch(cockpitTabProvider);
  final clusterPage = ref.watch(cockpitClusterPageProvider);
  final uiStyle = ref.watch(cockpitUiStyleProvider);
  final isUsbTransport = ref.watch(
    obdConnectionModeProvider.select((s) => s.isUsbTransport),
  );
  final galaEnabled = ref.watch(
    appSettingsProvider.select((s) => s.speedAutoVolume.enabled),
  );
  final speedSourceMode = ref.watch(
    appSettingsProvider.select((s) => s.speedSourceMode),
  );
  final rsSlotOverrides = uiStyle.isRetroRs
      ? ref.watch(rsReadoutSlotsProvider)
      : const <String, RsMetricId>{};
  final cockpitLayout = ref.watch(
    appSettingsProvider.select((s) => s.cockpitLayout),
  );
  final obdNotifier = ref.read(obdConnectionModeProvider.notifier);

  final resolved = resolveObdPollingConfig(
    activeTab: activeTab,
    clusterPage: clusterPage,
    uiStyle: uiStyle,
    isUsbTransport: isUsbTransport,
    rsSlotOverrides: rsSlotOverrides,
    cockpitLayout: cockpitLayout,
    galaEnabled: galaEnabled,
    speedSourceMode: speedSourceMode,
  );

  Future.microtask(() {
    obdNotifier.updatePollingProfile(
      resolved.profile,
      includeExtendedPids: true,
      extraPriorityPids: resolved.extraPriorityPids,
    );
  });
});

/// Pantalla Principal de **RS Digital Cockpit**.
/// Sin barra superior: todo el control de navegación reside en la barra inferior,
/// los medidores reciben telemetría de forma aislada y el botón Atrás del sistema
/// retrocede paso a paso entre submenús y pestañas.
class CockpitDashboardScreen extends ConsumerStatefulWidget {
  const CockpitDashboardScreen({super.key});

  @override
  ConsumerState<CockpitDashboardScreen> createState() =>
      _CockpitDashboardScreenState();
}

class _CockpitDashboardScreenState
    extends ConsumerState<CockpitDashboardScreen> {
  DateTime? _lastExitBackPressAt;

  void _handleSystemBack() {
    final activeTab = ref.read(cockpitTabProvider);
    final uiStyle = ref.read(cockpitUiStyleProvider);

    // 0. Si está activo el modo pantalla completa, restaurar barras primero
    if (ref.read(cockpitBarsHiddenProvider)) {
      ref.read(cockpitBarsHiddenProvider.notifier).show();
      return;
    }

    // 1. Si está abierto un submenú móvil de Ajustes, volver a la lista de Ajustes
    if (activeTab == CockpitSectionTab.settingsHub &&
        ref.read(settingsMobileDetailOpenProvider)) {
      ref.read(settingsMobileDetailOpenProvider.notifier).setOpen(false);
      return;
    }

    // 2. Si está en modo R.S. Monitor, cerrar Fuerzas G o volver a Instrumentos (centro)
    if (uiStyle.isRetroRs && activeTab == CockpitSectionTab.cockpitHud) {
      if (ref.read(rsGForcesOverlayOpenProvider)) {
        ref.read(rsGForcesOverlayOpenProvider.notifier).close();
        return;
      }
      if (ref.read(rsCockpitPageProvider) !=
          RsCockpitPageNotifier.instrumentsPage) {
        ref
            .read(rsCockpitPageProvider.notifier)
            .selectPage(RsCockpitPageNotifier.instrumentsPage);
        final ctrl = ref.read(rsCockpitPageControllerProvider);
        if (ctrl.hasClients) {
          ctrl.animateToPage(
            RsCockpitPageNotifier.instrumentsPage,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        }
        return;
      }
    }

    // 3. Si está en Cockpit moderno viendo Eco o Parámetros de motor, regresar al tacómetro (centro)
    if (activeTab == CockpitSectionTab.cockpitHud &&
        ref.read(cockpitClusterPageProvider) != CockpitClusterPage.rpmOnly) {
      ref
          .read(cockpitClusterPageProvider.notifier)
          .selectPage(CockpitClusterPage.rpmOnly);
      final ctrl = ref.read(cockpitPageControllerProvider);
      if (ctrl.hasClients) {
        ctrl.animateToPage(
          CockpitClusterPage.rpmOnly.index,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }

    // 3. Retroceder en el historial de pestañas hacia Cockpit
    if (ref.read(cockpitTabProvider.notifier).handleBackNavigation()) {
      return;
    }

    // 4. Ya en Cockpit raíz: confirmar doble toque para salir de la app
    final now = DateTime.now();
    if (_lastExitBackPressAt == null ||
        now.difference(_lastExitBackPressAt!) > const Duration(seconds: 2)) {
      _lastExitBackPressAt = now;
      final l10n = context.l10n;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            content: Text(
              l10n.pick(
                'Presiona atrás de nuevo para salir',
                'Press back again to exit',
              ),
            ),
          ),
        );
      return;
    }

    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final activeTab = ref.watch(cockpitTabProvider);
    final uiStyle = ref.watch(cockpitUiStyleProvider);
    final barsHidden = ref.watch(cockpitBarsHiddenProvider);
    ref.watch(blackboxRealtimeProvider);
    ref.watch(obdPollingProfileSyncProvider);
    ref.watch(speedAutoVolumeProvider);
    ref.watch(openHeadunitProvider.select((s) => s.isInstalled));
    ref.watch(openHeadunitNightModeSyncProvider);
    ref.watch(appSettingsProvider.select((s) => s.hardwareProfile.loaded));
    ref.watch(tripSessionProvider.select((s) => s.startedAt));
    ref.watch(drivingEcoProvider.select((s) => s.hasSamples));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleSystemBack();
      },
      child: uiStyle.isRetroRs
          ? _RsRetroCockpitShell(
              activeTab: activeTab,
              barsHidden: barsHidden,
              onOpenAppsDrawer: () => showCabinAppsDrawerSheet(context),
            )
          : Scaffold(
              body: SafeArea(
                child: Stack(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isLandscapeWide = constraints.maxWidth >= 800 &&
                            constraints.maxHeight >= 460;

                        return Padding(
                          padding: barsHidden
                              ? const EdgeInsets.all(6)
                              : EdgeInsets.symmetric(
                                  horizontal: isLandscapeWide ? 14 : 10,
                                  vertical: 8,
                                ),
                          child: Column(
                            children: [
                              if (!barsHidden) ...[
                                _ModernCockpitTopHeader(
                                  activeTab: activeTab,
                                ),
                                const SizedBox(height: 8),
                                const AppUpdateAvailableBanner(),
                                const AaTurnByTurnBanner(),
                              ],
                              const AaCallOverlayBanner(),

                              // Contenido Principal Responsivo (se adapta al 100% en pantalla completa)
                              Expanded(
                                child: switch (activeTab) {
                                  CockpitSectionTab.cockpitHud =>
                                    isLandscapeWide
                                        ? const _LandscapeModularCockpitView()
                                        : const _CompactModularCockpitView(),
                                  CockpitSectionTab.multimediaHub =>
                                    const MultimediaHubScreen(),
                                  CockpitSectionTab.androidAuto =>
                                    const AndroidAutoHubScreen(),
                                  CockpitSectionTab.trackMapGps =>
                                    const TrackMapScreen(
                                      isMiniLiveMap: false,
                                    ),
                                  CockpitSectionTab.digitalGarage =>
                                    const VehicleGarageScreen(),
                                  CockpitSectionTab.ecuDiagnostics =>
                                    const DtcDiagnosticSheet(),
                                  CockpitSectionTab.blackboxCloud =>
                                    const BlackboxHubScreen(),
                                  CockpitSectionTab.settingsHub =>
                                    const SettingsHubScreen(),
                                },
                              ),
                              if (!barsHidden) ...[
                                const SizedBox(height: 8),
                                // Dock Inferior Unificado
                                LauncherDockWidget(
                                  onOpenAppsDrawer: () =>
                                      showCabinAppsDrawerSheet(context),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                    if (barsHidden)
                      const Positioned(
                        top: 6,
                        right: 6,
                        child: _RestoreBarsFloatingButton(),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Diálogo compartido para reiniciar las métricas de viaje desde cabecera (Moderno o R.S.).
Future<void> _confirmResetTripDialog(
  BuildContext context,
  WidgetRef ref,
  AppL10n l10n,
) async {
  final retro = RsRetroPalette.maybeOf(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        l10n.pick('¿REINICIAR VIAJE?', 'RESET TRIP?'),
        style: retro != null
            ? AppTheme.rsMatrixStyle(fontSize: 18, color: retro.ink)
            : AppTheme.renaultSportHeaderStyle(
                fontSize: 18,
                color: Theme.of(ctx).colorScheme.primary,
              ),
      ),
      content: Text(
        l10n.pick(
          'Reinicia el cronómetro, promedios y picos de viaje (Vehículo y Fuerzas G). Mantiene tu calibración y grabaciones.',
          'Start a new average and peak session for Vehicle and G forces. Calibration and recordings stay intact.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.pick('CANCELAR', 'KEEP TRIP')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(l10n.pick('REINICIAR', 'RESET TRIP')),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    ref.read(tripSessionProvider.notifier).resetTrip();
  }
}

/// Cabecera superior en **RS Moderno** con reloj, viaje, tema y pantalla completa.
class _ModernCockpitTopHeader extends ConsumerWidget {
  final CockpitSectionTab activeTab;

  const _ModernCockpitTopHeader({
    required this.activeTab,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tripDuration = ref.watch(
      tripSessionProvider.select((s) => s.formattedDuration),
    );
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final onSurface = theme.colorScheme.onSurface;
    final title = activeTab == CockpitSectionTab.cockpitHud
        ? l10n.pick('RS MODERNO', 'RS MODERN')
        : activeTab.localizedLabel(l10n);

    return Container(
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.dividerColor, width: 1.2),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RS DIGITAL COCKPIT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                    color: RenaultSportPalette.subtleText(context),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title.toUpperCase(),
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 22,
                      color: onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StreamBuilder<int>(
            stream: Stream<int>.periodic(const Duration(seconds: 15), (i) => i),
            builder: (ctx, _) {
              if (MediaQuery.sizeOf(ctx).width < 700) {
                return const SizedBox.shrink();
              }
              final now = DateTime.now();
              final text =
                  '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(
                  text,
                  style: AppTheme.telemetryNumericStyle(
                    fontSize: 20,
                    color: onSurface,
                  ),
                ),
              );
            },
          ),
          SizedBox(
            height: 48,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ref.watch(
                    openHeadunitProvider.select((s) => s.isInstalled))) ...[
                  _ModernHeaderIconButton(
                    key: const ValueKey<String>('header_voice_assist_button'),
                    icon: Icons.mic_rounded,
                    tooltip: l10n.pick(
                      'Asistente de voz (Android Auto)',
                      'Voice assistant (Android Auto)',
                    ),
                    borderColor: primary.withValues(alpha: 0.45),
                    onPressed: () => ref
                        .read(openHeadunitProvider.notifier)
                        .triggerVoiceAssistant(),
                  ),
                  const SizedBox(width: 6),
                ],
                _ModernHeaderActionButton(
                  label: l10n.pick('VIAJE', 'RESET TRIP'),
                  sublabel: tripDuration,
                  borderColor: primary.withValues(alpha: 0.45),
                  onPressed: () => _confirmResetTripDialog(context, ref, l10n),
                ),
                const SizedBox(width: 6),
                _ModernHeaderActionButton(
                  label: l10n.pick('TEMA', 'THEME'),
                  borderColor: theme.dividerColor,
                  onPressed: () => showRsStylePickerDialog(context, ref),
                ),
                const SizedBox(width: 6),
                _ModernHeaderIconButton(
                  icon: Icons.fullscreen_rounded,
                  tooltip: l10n.pick(
                    'Pantalla completa (ocultar barras)',
                    'Fullscreen (hide bars)',
                  ),
                  borderColor: theme.dividerColor,
                  onPressed: () => ref
                      .read(cockpitBarsHiddenProvider.notifier)
                      .setHidden(true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModernHeaderIconButton extends ConsumerWidget {
  final IconData icon;
  final String tooltip;
  final Color borderColor;
  final VoidCallback onPressed;

  const _ModernHeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.borderColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            ref.read(tactileSoundProvider.notifier).playTap();
            onPressed();
          },
          child: Container(
            width: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor, width: 1.3),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 22, color: theme.colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

class _ModernHeaderActionButton extends ConsumerWidget {
  final String label;
  final String? sublabel;
  final Color borderColor;
  final VoidCallback onPressed;

  const _ModernHeaderActionButton({
    required this.label,
    this.sublabel,
    required this.borderColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          ref.read(tactileSoundProvider.notifier).playTap();
          onPressed();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: 1.3),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: onSurface,
                  ),
                ),
              ),
              if (sublabel != null && sublabel!.isNotEmpty) ...[
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    sublabel!,
                    maxLines: 1,
                    style: AppTheme.telemetryNumericStyle(
                      fontSize: 11,
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shell completo estilo **R.S. Monitor** (oscuro negro/naranja o claro naranja invertido), conservando los botones inferiores y el modo pantalla completa.
class _RsRetroCockpitShell extends ConsumerWidget {
  final CockpitSectionTab activeTab;
  final bool barsHidden;
  final VoidCallback onOpenAppsDrawer;

  const _RsRetroCockpitShell({
    required this.activeTab,
    required this.barsHidden,
    required this.onOpenAppsDrawer,
  });

  String _headerTitle(CockpitSectionTab tab, AppL10n l10n) {
    if (tab == CockpitSectionTab.cockpitHud) {
      return 'R.S. MONITOR';
    }
    return tab.localizedLabel(l10n);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final tripDuration = ref.watch(
      tripSessionProvider.select((s) => s.formattedDuration),
    );

    final mainFrameDecoration = BoxDecoration(
      color: retro.bg,
      border: Border.all(color: retro.ink, width: 2.0),
    );

    return Scaffold(
      backgroundColor: retro.chromeBg,
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: barsHidden
                  ? const EdgeInsets.all(6)
                  : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!barsHidden) ...[
                    // 1. Cabecera fija R.S. Monitor (oscuro o claro invertido naranja)
                    Container(
                      padding: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom:
                              BorderSide(color: retro.chromeLine, width: 2.0),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'RS DIGITAL COCKPIT',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.rsMatrixStyle(
                                    fontSize: 10.5,
                                    letterSpacing: 1.6,
                                    color: retro.chromeInk,
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _headerTitle(activeTab, l10n),
                                    style: AppTheme.rsMatrixStyle(
                                      fontSize: 28,
                                      color: retro.chromeInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _RetroHeaderClock(color: retro.chromeInk),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 50,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (ref.watch(
                                  openHeadunitProvider
                                      .select((s) => s.isInstalled),
                                )) ...[
                                  Tooltip(
                                    message: l10n.pick(
                                      'Asistente de voz (Android Auto)',
                                      'Voice assistant (Android Auto)',
                                    ),
                                    child: Material(
                                      color: retro.bg,
                                      child: InkWell(
                                        key: const ValueKey<String>(
                                          'header_voice_assist_button',
                                        ),
                                        onTap: () {
                                          ref
                                              .read(
                                                tactileSoundProvider.notifier,
                                              )
                                              .playTap();
                                          ref
                                              .read(
                                                openHeadunitProvider.notifier,
                                              )
                                              .triggerVoiceAssistant();
                                        },
                                        child: Container(
                                          width: 46,
                                          decoration: BoxDecoration(
                                            border: Border.all(
                                              color: retro.ink,
                                              width: 2.0,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Icon(
                                            Icons.mic_rounded,
                                            size: 22,
                                            color: retro.ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                RsActionButton(
                                  label: l10n.pick('VIAJE', 'RESET TRIP'),
                                  sublabel: tripDuration,
                                  fontSize: 12.5,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  onPressed: () => _confirmResetTripDialog(
                                    context,
                                    ref,
                                    l10n,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                RsActionButton(
                                  label: l10n.pick('TEMA', 'THEME'),
                                  fontSize: 13,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  onPressed: () =>
                                      showRsStylePickerDialog(context, ref),
                                ),
                                const SizedBox(width: 6),
                                Tooltip(
                                  message: l10n.pick(
                                    'Pantalla completa (ocultar barras)',
                                    'Fullscreen (hide bars)',
                                  ),
                                  child: Material(
                                    color: retro.bg,
                                    child: InkWell(
                                      onTap: () {
                                        ref
                                            .read(tactileSoundProvider.notifier)
                                            .playTap();
                                        ref
                                            .read(cockpitBarsHiddenProvider
                                                .notifier)
                                            .setHidden(true);
                                      },
                                      child: Container(
                                        width: 50,
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: retro.ink,
                                            width: 2.0,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.fullscreen_rounded,
                                          size: 24,
                                          color: retro.ink,
                                        ),
                                      ),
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
                    const AppUpdateAvailableBanner(),
                    const AaTurnByTurnBanner(),
                  ],
                  const AaCallOverlayBanner(),

                  // 2. Panel principal enmarcado (ocupa 100% en pantalla completa)
                  Expanded(
                    child: Container(
                      padding: EdgeInsets.all(barsHidden ? 8 : 10),
                      decoration: mainFrameDecoration,
                      child: switch (activeTab) {
                        CockpitSectionTab.cockpitHud =>
                          const RsMonitorWorkspace(),
                        CockpitSectionTab.trackMapGps => const TrackMapScreen(),
                        CockpitSectionTab.digitalGarage =>
                          const VehicleGarageScreen(),
                        CockpitSectionTab.multimediaHub =>
                          const MultimediaHubScreen(),
                        CockpitSectionTab.androidAuto =>
                          const AndroidAutoHubScreen(),
                        CockpitSectionTab.ecuDiagnostics =>
                          const DtcDiagnosticSheet(),
                        CockpitSectionTab.blackboxCloud =>
                          const BlackboxHubScreen(),
                        CockpitSectionTab.settingsHub =>
                          const SettingsHubScreen(),
                      },
                    ),
                  ),

                  if (!barsHidden) ...[
                    const SizedBox(height: 6),

                    // 3. Barra inferior con tus botones originales + Apps en estilo R.S.
                    LauncherDockWidget(
                      onOpenAppsDrawer: onOpenAppsDrawer,
                    ),
                  ],
                ],
              ),
            ),
            if (barsHidden)
              const Positioned(
                top: 6,
                right: 6,
                child: _RestoreBarsFloatingButton(),
              ),
          ],
        ),
      ),
    );
  }
}

class _RestoreBarsFloatingButton extends ConsumerWidget {
  const _RestoreBarsFloatingButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context);
    final theme = Theme.of(context);

    return Tooltip(
      message: l10n.pick(
        'Mostrar barras superior e inferior',
        'Show top and bottom bars',
      ),
      child: Material(
        color: retro != null
            ? retro.panel.withValues(alpha: 0.90)
            : theme.colorScheme.surface.withValues(alpha: 0.88),
        borderRadius:
            retro != null ? BorderRadius.zero : BorderRadius.circular(10),
        child: InkWell(
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(10),
          onTap: () {
            ref.read(tactileSoundProvider.notifier).playTap();
            ref.read(cockpitBarsHiddenProvider.notifier).show();
          },
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius:
                  retro != null ? BorderRadius.zero : BorderRadius.circular(10),
              border: Border.all(
                color: retro != null ? retro.ink : theme.dividerColor,
                width: retro != null ? 1.8 : 1.2,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.fullscreen_exit_rounded,
              size: 20,
              color: retro != null ? retro.ink : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _RetroHeaderClock extends StatelessWidget {
  final Color color;

  const _RetroHeaderClock({
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: Stream<int>.periodic(const Duration(seconds: 15), (i) => i),
      builder: (_, __) {
        final now = DateTime.now();
        final text =
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
        return LayoutBuilder(
          builder: (ctx, _) {
            if (MediaQuery.sizeOf(ctx).width < 700) {
              return const SizedBox.shrink();
            }
            return Text(
              text,
              style: AppTheme.rsMatrixStyle(fontSize: 24, color: color),
            );
          },
        );
      },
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
        CockpitClusterPage.engineGauges.index,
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
        CockpitClusterPage.engineGauges.index,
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
/// - Página 0 (izquierda): Renault Driving Eco².
/// - Página 1 (centro por defecto): Tacómetro 100% RPM (`010C1`), liberando carga Bluetooth.
/// - Página 2 (derecha): Mini-gauges radiales de parámetros del motor (0% carga de RPM).
class _SwipeableTelemetryClusterCard extends ConsumerWidget {
  const _SwipeableTelemetryClusterCard();

  void _goToPage(WidgetRef ref, CockpitClusterPage target) {
    ref.read(cockpitClusterPageProvider.notifier).selectPage(target);
    final controller = ref.read(cockpitPageControllerProvider);
    if (controller.hasClients) {
      controller.animateToPage(
        target.index,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final activePage = ref.watch(cockpitClusterPageProvider);
    final pageController = ref.watch(cockpitPageControllerProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEcoPage = activePage == CockpitClusterPage.drivingEco;
    final isRpmPage = activePage == CockpitClusterPage.rpmOnly;
    final isGaugesPage = activePage == CockpitClusterPage.engineGauges;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          children: [
            // Barra compacta solo con iconos, editor de tarjetas e indicador de páginas (sin Hz)
            Row(
              children: [
                _ClusterModeIconPill(
                  icon: Icons.eco_rounded,
                  tooltip: 'Driving Eco',
                  selected: isEcoPage,
                  primary: primary,
                  isDark: isDark,
                  onTap: () => _goToPage(ref, CockpitClusterPage.drivingEco),
                ),
                const SizedBox(width: 6),
                _ClusterModeIconPill(
                  icon: Icons.speed_rounded,
                  tooltip: l10n.pick('Tacómetro RPM', 'RPM Tachometer'),
                  selected: isRpmPage,
                  primary: primary,
                  isDark: isDark,
                  onTap: () => _goToPage(ref, CockpitClusterPage.rpmOnly),
                ),
                const SizedBox(width: 6),
                _ClusterModeIconPill(
                  icon: Icons.tune_rounded,
                  tooltip:
                      l10n.pick('Parámetros del motor', 'Engine parameters'),
                  selected: isGaugesPage,
                  primary: primary,
                  isDark: isDark,
                  onTap: () => _goToPage(ref, CockpitClusterPage.engineGauges),
                ),
                const Spacer(),
                const _SimulatorTempQuickChip(),
                Tooltip(
                  message: l10n.pick(
                    'Personalizar tarjetas del Cockpit',
                    'Customize Cockpit cards',
                  ),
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
                    _PageDot(active: isEcoPage, primary: primary),
                    const SizedBox(width: 4),
                    _PageDot(active: isRpmPage, primary: primary),
                    const SizedBox(width: 4),
                    _PageDot(active: isGaugesPage, primary: primary),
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
                  final safeIndex =
                      index.clamp(0, CockpitClusterPage.values.length - 1);
                  ref.read(cockpitClusterPageProvider.notifier).selectPage(
                        CockpitClusterPage.values[safeIndex],
                      );
                },
                children: const [
                  DrivingEcoModernPanel(),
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
        : RenaultSportPalette.shiftGreen(context);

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

class _ClusterModeIconPill extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final Color primary;
  final bool isDark;
  final VoidCallback onTap;

  const _ClusterModeIconPill({
    required this.icon,
    required this.tooltip,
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

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? primary : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? primary
                  : (isDark ? Colors.white24 : Colors.black12),
            ),
          ),
          child: Icon(icon, size: 17, color: fg),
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
