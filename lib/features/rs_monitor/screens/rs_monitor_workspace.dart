import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../android_auto/widgets/aa_animated_tbt_widget.dart';
import '../../cloud_sync_fcm/blackbox_realtime_service.dart';
import '../../map_track/track_map_screen.dart';
import '../../sensors/g_force_sensor_service.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/elm327_service.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import '../providers/rs_driving_eco_provider.dart';
import '../providers/rs_readout_slots_provider.dart';
import '../providers/rs_trip_session_provider.dart';
import '../services/tactile_sound_service.dart';
import '../widgets/rs_retro_widgets.dart';

/// Página horizontal del Cockpit en modo R.S. Monitor:
/// - `0`: Driving Eco² (Puntuación ecológica, cambio eficiente, inercia).
/// - `1`: Instrumentos principales por defecto (Velocidad, Marcha, RPM, TPS, Coolant, G/Mapa).
/// - `2`: Performance (0-100, ¼ milla, medias y picos de viaje).
class RsCockpitPageNotifier extends Notifier<int> {
  static const int ecoPage = 0;
  static const int instrumentsPage = 1;
  static const int performancePage = 2;

  @override
  int build() => instrumentsPage;

  void selectPage(int page) => state = page.clamp(ecoPage, performancePage);
}

final rsCockpitPageProvider =
    NotifierProvider<RsCockpitPageNotifier, int>(RsCockpitPageNotifier.new);

final rsCockpitPageControllerProvider =
    Provider.autoDispose<PageController>((ref) {
  final controller = PageController(
    initialPage: ref.read(rsCockpitPageProvider).clamp(
          RsCockpitPageNotifier.ecoPage,
          RsCockpitPageNotifier.performancePage,
        ),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

/// Controla si la vista detallada **G FORCES** está abierta mediante el botón
/// `OPEN G FORCES` dentro del espacio principal R.S. Monitor.
class RsGForcesOverlayNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;
  void close() => state = false;
}

final rsGForcesOverlayOpenProvider =
    NotifierProvider<RsGForcesOverlayNotifier, bool>(
  RsGForcesOverlayNotifier.new,
);

/// Modo del panel derecho en **R.S. Monitor Instrumentos**: `Fuerzas G`, `Mini Mapa GPS` o `Turn-by-Turn`.
enum RsInstrumentsRightPanel {
  gForces,
  miniMap,
  turnByTurn;

  static RsInstrumentsRightPanel fromName(String? raw) {
    return RsInstrumentsRightPanel.values.firstWhere(
      (v) => v.name == raw,
      orElse: () => RsInstrumentsRightPanel.gForces,
    );
  }
}

class RsInstrumentsRightPanelNotifier
    extends Notifier<RsInstrumentsRightPanel> {
  static const String _prefKey = 'rs_monitor_right_panel_v1';

  @override
  RsInstrumentsRightPanel build() {
    _loadSaved();
    return RsInstrumentsRightPanel.gForces;
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null) {
        state = RsInstrumentsRightPanel.fromName(raw);
      }
    } catch (_) {}
  }

  Future<void> setPanel(RsInstrumentsRightPanel panel) async {
    state = panel;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, panel.name);
    } catch (_) {}
  }

  Future<void> toggle() => setPanel(
        switch (state) {
          RsInstrumentsRightPanel.gForces => RsInstrumentsRightPanel.miniMap,
          RsInstrumentsRightPanel.miniMap => RsInstrumentsRightPanel.turnByTurn,
          RsInstrumentsRightPanel.turnByTurn => RsInstrumentsRightPanel.gForces,
        },
      );
}

final rsInstrumentsRightPanelProvider =
    NotifierProvider<RsInstrumentsRightPanelNotifier, RsInstrumentsRightPanel>(
  RsInstrumentsRightPanelNotifier.new,
);

/// Espacio principal **R.S. MONITOR** sin menú superior de sub-pestañas:
/// - Deslizamiento horizontal entre `ECO` (pág. 0), `INSTRUMENTS` por defecto (pág. 1) y `PERFORMANCE` (pág. 2).
/// - Botón `OPEN G FORCES` en Performance abre la telemetría G detallada con botón de regreso.
/// - `LAPS` vive únicamente en la pestaña `TRACK` del dock inferior.
class RsMonitorWorkspace extends ConsumerWidget {
  const RsMonitorWorkspace({super.key});

  void _animateToPage(WidgetRef ref, int page) {
    final target = page.clamp(
      RsCockpitPageNotifier.ecoPage,
      RsCockpitPageNotifier.performancePage,
    );
    ref.read(rsCockpitPageProvider.notifier).selectPage(target);
    final ctrl = ref.read(rsCockpitPageControllerProvider);
    if (ctrl.hasClients) {
      ctrl.animateToPage(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final gOverlayOpen = ref.watch(rsGForcesOverlayOpenProvider);
    final activePage = ref.watch(rsCockpitPageProvider);
    final pageController = ref.watch(rsCockpitPageControllerProvider);

    if (gOverlayOpen) {
      return const _RsGForcesTab();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: PageView(
            controller: pageController,
            onPageChanged: (idx) =>
                ref.read(rsCockpitPageProvider.notifier).selectPage(idx),
            children: const <Widget>[
              _RsDrivingEcoTab(),
              _RsInstrumentsTab(),
              _RsPerformanceTab(),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PagePillIndicator(
                  label: 'DRIVING ECO',
                  selected: activePage == RsCockpitPageNotifier.ecoPage,
                  retro: retro,
                  onTap: () =>
                      _animateToPage(ref, RsCockpitPageNotifier.ecoPage),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_left_rounded, size: 16, color: retro.muted),
                const SizedBox(width: 4),
                _PagePillIndicator(
                  label: l10n.pick('INSTRUMENTOS', 'INSTRUMENTS'),
                  selected: activePage == RsCockpitPageNotifier.instrumentsPage,
                  retro: retro,
                  onTap: () => _animateToPage(
                    ref,
                    RsCockpitPageNotifier.instrumentsPage,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 16, color: retro.muted),
                const SizedBox(width: 4),
                _PagePillIndicator(
                  label: l10n.pick('RENDIMIENTO', 'PERFORMANCE'),
                  selected: activePage == RsCockpitPageNotifier.performancePage,
                  retro: retro,
                  onTap: () => _animateToPage(
                    ref,
                    RsCockpitPageNotifier.performancePage,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PagePillIndicator extends ConsumerWidget {
  final String label;
  final bool selected;
  final RsRetroPalette retro;
  final VoidCallback onTap;

  const _PagePillIndicator({
    required this.label,
    required this.selected,
    required this.retro,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InkWell(
      onTap: () {
        ref.read(tactileSoundProvider.notifier).playTap();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? retro.inverseBg : retro.panel,
          border: Border.all(
            color: selected ? retro.ink : retro.line,
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: AppTheme.rsMatrixStyle(
            fontSize: 11.5,
            color: selected ? retro.inverseFg : retro.muted,
          ),
        ),
      ),
    );
  }
}

/// Pantalla estilo **R.S. Monitor** para **Driving Eco** (izquierda de Instrumentos).
class _RsDrivingEcoTab extends ConsumerWidget {
  const _RsDrivingEcoTab();

  IconData _tipIcon(DrivingEcoState eco) {
    if (!eco.isDrivingNow) return Icons.pause_circle_outline_rounded;
    if (eco.isHardBrakingNow) return Icons.warning_amber_rounded;
    if (eco.isCoastingNow) return Icons.eco_rounded;
    if (eco.shiftAdvice == EcoShiftAdvice.shiftUp) {
      return Icons.arrow_upward_rounded;
    }
    if (eco.shiftAdvice == EcoShiftAdvice.shiftDown) {
      return Icons.arrow_downward_rounded;
    }
    if (eco.isHeavyThrottleNow) return Icons.bolt_rounded;
    return Icons.eco_rounded;
  }

  IconData _shiftIcon(EcoShiftAdvice advice) => switch (advice) {
        EcoShiftAdvice.idle => Icons.pause_rounded,
        EcoShiftAdvice.optimal => Icons.check_rounded,
        EcoShiftAdvice.shiftUp => Icons.arrow_upward_rounded,
        EcoShiftAdvice.shiftDown => Icons.arrow_downward_rounded,
        EcoShiftAdvice.coasting => Icons.eco_rounded,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final eco = ref.watch(drivingEcoProvider);

    final ecoLeaves = eco.hasSamples ? eco.ecoLeaves : 0;
    final shiftUrgent = eco.shiftAdvice == EcoShiftAdvice.shiftUp ||
        eco.shiftAdvice == EcoShiftAdvice.shiftDown;
    final liveLowAlert = eco.isDrivingNow && eco.instantaneousEcoRatio < 0.48;
    final liveChipLabel = !eco.isDrivingNow
        ? l10n.pick('PAUSA', 'PAUSE')
        : (eco.instantaneousEcoRatio >= 0.72
            ? 'ECO'
            : (eco.instantaneousEcoRatio >= 0.48
                ? 'MED'
                : l10n.pick('ALTO', 'HIGH')));

    return LayoutBuilder(
      builder: (context, outerConstraints) {
        final s = (outerConstraints.maxHeight / 400.0).clamp(0.85, 1.35);
        final isWide = outerConstraints.maxWidth >= 560;
        final topBarHeight = (46 * s).clamp(42.0, 56.0);
        final footerHeight = (48 * s).clamp(44.0, 56.0);

        final topBar = Container(
          height: topBarHeight,
          padding: EdgeInsets.symmetric(horizontal: (12 * s).clamp(10.0, 16.0)),
          decoration: BoxDecoration(
            color: liveLowAlert ? retro.inverseBg : retro.panel,
            border: Border.all(color: retro.ink, width: 2.0),
          ),
          child: Row(
            children: [
              Icon(
                _tipIcon(eco),
                size: (22 * s).clamp(18.0, 28.0),
                color: liveLowAlert ? retro.inverseFg : retro.ink,
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 52,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    eco.isDrivingNow
                        ? eco.currentTip.localizedTitle(l10n)
                        : 'DRIVING ECO',
                    maxLines: 1,
                    style: AppTheme.rsMatrixStyle(
                      fontSize: (16 * s).clamp(14.0, 21.0),
                      color: liveLowAlert ? retro.inverseFg : retro.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                l10n.pick('AHORA', 'LIVE'),
                style: AppTheme.rsMatrixStyle(
                  fontSize: (11.5 * s).clamp(10.5, 14.5),
                  color: liveLowAlert ? retro.inverseFg : retro.muted,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 42,
                child: Row(
                  children: List<Widget>.generate(10, (i) {
                    final lit = eco.hasSamples &&
                        (i + 1) / 10.0 <= eco.instantaneousEcoRatio + 0.04;
                    return Expanded(
                      child: Container(
                        height: (22 * s).clamp(18.0, 30.0),
                        margin: EdgeInsets.only(
                          right: i == 9 ? 0 : (isWide ? 4 : 2),
                        ),
                        decoration: BoxDecoration(
                          color: liveLowAlert
                              ? (lit
                                  ? retro.inverseFg
                                  : retro.inverseBg.withValues(alpha: 0.2))
                              : (lit ? retro.accent : retro.bg),
                          border: Border.all(
                            color: liveLowAlert ? retro.inverseFg : retro.line,
                            width: 1.2,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: liveLowAlert ? retro.bg : retro.inverseBg,
                  border: Border.all(
                    color: liveLowAlert ? retro.inverseFg : retro.ink,
                    width: 1.2,
                  ),
                ),
                child: Text(
                  liveChipLabel,
                  style: AppTheme.rsMatrixStyle(
                    fontSize: (11 * s).clamp(10.0, 14.0),
                    color: liveLowAlert ? retro.ink : retro.inverseFg,
                  ),
                ),
              ),
            ],
          ),
        );

        final scoreCard = Container(
          padding: EdgeInsets.symmetric(
            horizontal: (12 * s).clamp(9.0, 16.0),
            vertical: (8 * s).clamp(6.0, 12.0),
          ),
          decoration: BoxDecoration(
            color: retro.panel,
            border: Border.all(color: retro.ink, width: 1.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'SCORE ECO',
                    style: AppTheme.rsMatrixStyle(
                      fontSize: (13.5 * s).clamp(12.0, 17.0),
                      color: retro.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        eco.localizedRatingLabel(l10n),
                        style: AppTheme.rsMatrixStyle(
                          fontSize: (13.5 * s).clamp(12.0, 17.0),
                          color: retro.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: retro.bg,
                      border: Border.all(color: retro.line, width: 1.2),
                    ),
                    child: Text(
                      eco.activeSourceLabel,
                      style: AppTheme.rsMatrixStyle(
                        fontSize: (10.5 * s).clamp(10.0, 13.5),
                        color: retro.ink,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          eco.hasSamples ? '${eco.overallScore.round()}' : '--',
                          style: rsReadingTextStyle(retro, fontSize: 78),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '/100',
                          style: AppTheme.rsMatrixStyle(
                            fontSize: 20,
                            color: retro.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < 5; i++)
                              Padding(
                                padding: const EdgeInsets.only(right: 5),
                                child: Icon(
                                  Icons.eco_rounded,
                                  size: (24 * s).clamp(19.0, 30.0),
                                  color: i < ecoLeaves
                                      ? retro.ink
                                      : retro.line.withValues(alpha: 0.38),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$ecoLeaves/5',
                    style: AppTheme.rsMatrixStyle(
                      fontSize: (14 * s).clamp(12.0, 18.0),
                      color: retro.ink,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        final gearLabel = eco.liveGear > 0
            ? 'M${eco.liveGear}'
            : (eco.isDrivingNow ? '--' : 'N');
        final gearActionCard = Container(
          padding: EdgeInsets.symmetric(
            horizontal: (10 * s).clamp(8.0, 14.0),
            vertical: (6 * s).clamp(5.0, 10.0),
          ),
          decoration: BoxDecoration(
            color: shiftUrgent ? retro.inverseBg : retro.panel,
            border: Border.all(
              color: retro.ink,
              width: (shiftUrgent || eco.isCoastingNow) ? 2.0 : 1.5,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: (68 * s).clamp(58.0, 88.0),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: retro.bg,
                  border: Border.all(
                    color: shiftUrgent ? retro.inverseFg : retro.line,
                    width: 1.2,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      l10n.pick('MARCHA', 'GEAR'),
                      maxLines: 1,
                      style: AppTheme.rsMatrixStyle(
                        fontSize: (9.5 * s).clamp(9.0, 12.0),
                        color: retro.muted,
                      ),
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          gearLabel,
                          style: rsReadingTextStyle(
                            retro,
                            fontSize: 28,
                            color: retro.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _shiftIcon(eco.shiftAdvice),
                              size: (22 * s).clamp(18.0, 28.0),
                              color: shiftUrgent ? retro.inverseFg : retro.ink,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              eco.shiftAdvice.localizedShortLabel(l10n),
                              style: AppTheme.rsMatrixStyle(
                                fontSize: (16.5 * s).clamp(14.5, 22.0),
                                color:
                                    shiftUrgent ? retro.inverseFg : retro.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Flexible(
                      flex: 4,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          eco.liveRpm > 0
                              ? '${eco.liveRpm.round()} RPM · ${eco.liveSpeedKmh.round()} KM/H'
                              : '${eco.liveSpeedKmh.round()} KM/H',
                          style: AppTheme.rsMatrixStyle(
                            fontSize: (12 * s).clamp(11.0, 15.0),
                            color: shiftUrgent ? retro.inverseFg : retro.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

        final summaryCard = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: (8 * s).clamp(6.0, 12.0),
                  vertical: (5 * s).clamp(4.0, 8.0),
                ),
                decoration: BoxDecoration(
                  color: retro.panel,
                  border: Border.all(
                    color: eco.isCoastingNow ? retro.ink : retro.line,
                    width: eco.isCoastingNow ? 2.0 : 1.3,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        l10n.pick('SIN CONSUMO', 'ZERO-FUEL'),
                        style: AppTheme.rsMatrixStyle(
                          fontSize: (10.5 * s).clamp(10.0, 13.0),
                          color: retro.muted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${eco.coastingDistanceKm.toStringAsFixed(2)} KM',
                          style: AppTheme.rsMatrixStyle(
                            fontSize: (20 * s).clamp(17.0, 28.0),
                            color: retro.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: (8 * s).clamp(6.0, 12.0),
                  vertical: (5 * s).clamp(4.0, 8.0),
                ),
                decoration: BoxDecoration(
                  color: retro.panel,
                  border: Border.all(color: retro.line, width: 1.3),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        l10n.pick('TIEMPO ECO', 'ECO TIME'),
                        style: AppTheme.rsMatrixStyle(
                          fontSize: (10.5 * s).clamp(10.0, 13.0),
                          color: retro.muted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${eco.ecoTimePercent.round()}%',
                          style: AppTheme.rsMatrixStyle(
                            fontSize: (20 * s).clamp(17.0, 28.0),
                            color: retro.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );

        final heroColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 50, child: scoreCard),
            const SizedBox(height: 6),
            Expanded(flex: 28, child: gearActionCard),
            const SizedBox(height: 6),
            Expanded(flex: 22, child: summaryCard),
          ],
        );

        final String accelLiveTag;
        if (eco.hasLiveTps) {
          final pedalState = eco.isHeavyThrottleNow
              ? l10n.pick('ALTO!', 'HIGH!')
              : (eco.instantAccelerationScore >= 80.0
                  ? l10n.pick('SUAVE', 'SMOOTH')
                  : 'MOD');
          accelLiveTag =
              '${l10n.pick('PEDAL', 'THROTTLE')} ${eco.liveThrottleTps.round()}% · $pedalState';
        } else if (eco.liveEngineLoad > 0.5) {
          accelLiveTag =
              '${l10n.pick('CARGA', 'LOAD')} ${eco.liveEngineLoad.round()}%';
        } else {
          final dvStr = eco.liveAccelKmhPerSec >= 0
              ? '+${eco.liveAccelKmhPerSec.toStringAsFixed(1)}'
              : eco.liveAccelKmhPerSec.toStringAsFixed(1);
          accelLiveTag = '$dvStr KM/H·S';
        }

        final String gearLiveTag;
        if (eco.shiftAdvice == EcoShiftAdvice.shiftUp) {
          gearLiveTag =
              '${eco.liveRpm.round()} RPM · ${l10n.pick('SUBIR!', 'SHIFT UP!')}';
        } else if (eco.shiftAdvice == EcoShiftAdvice.shiftDown) {
          gearLiveTag =
              '${eco.liveRpm.round()} RPM · ${l10n.pick('BAJAR!', 'DOWN!')}';
        } else if (eco.liveRpm > 0) {
          gearLiveTag = '${eco.liveRpm.round()} RPM · OK';
        } else {
          gearLiveTag = eco.shiftAdvice.localizedShortLabel(l10n);
        }

        final String anticLiveTag;
        if (eco.isHardBrakingNow) {
          anticLiveTag = l10n.pick('FRENO BRUSCO!', 'HARD BRAKE!');
        } else if (eco.isCoastingNow) {
          anticLiveTag = l10n.pick('INERCIA 0 L', 'COAST 0 L');
        } else {
          anticLiveTag =
              '${eco.liveSpeedKmh.round()} KM/H · ${l10n.pick('FLUIDO', 'FLOW')}';
        }

        final pillarsColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _EcoRetroPillarCard(
                retro: retro,
                icon: Icons.speed_rounded,
                title: l10n.pick('ACELERACIÓN', 'ACCELERATION'),
                liveTag: accelLiveTag,
                score: eco.accelerationScore,
                instantScore: eco.instantAccelerationScore,
                available: eco.hasSamples,
                isDrivingNow: eco.isDrivingNow,
                alertInverted: eco.isHeavyThrottleNow,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _EcoRetroPillarCard(
                retro: retro,
                icon: Icons.swap_vert_rounded,
                title: l10n.pick('CAMBIOS', 'GEAR SHIFT'),
                liveTag: gearLiveTag,
                score: eco.gearShiftScore,
                instantScore: eco.instantGearShiftScore,
                available: eco.hasSamples,
                isDrivingNow: eco.isDrivingNow,
                alertInverted: shiftUrgent,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _EcoRetroPillarCard(
                retro: retro,
                icon: Icons.timeline_rounded,
                title: l10n.pick('ANTICIPACIÓN', 'ANTICIPATION'),
                liveTag: anticLiveTag,
                score: eco.anticipationScore,
                instantScore: eco.instantAnticipationScore,
                available: eco.hasSamples,
                isDrivingNow: eco.isDrivingNow,
                alertInverted: eco.isHardBrakingNow,
                highlightPositive: eco.isCoastingNow,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: footerHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: retro.panel,
                        border: Border.all(color: retro.line, width: 1.2),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        eco.currentTip.localizedHint(l10n),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.rsMatrixStyle(
                          fontSize: (13 * s).clamp(11.5, 15.5),
                          color: retro.muted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: (132 * s).clamp(116.0, 160.0),
                    child: RsActionButton(
                      label: l10n.pick('REINICIAR', 'RESET'),
                      fontSize: (13 * s).clamp(12.0, 15.5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      onPressed: eco.hasSamples
                          ? () => ref
                              .read(drivingEcoProvider.notifier)
                              .resetEcoSession()
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            topBar,
            const SizedBox(height: 8),
            Expanded(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 40, child: heroColumn),
                        const SizedBox(width: 10),
                        Expanded(flex: 60, child: pillarsColumn),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 42, child: heroColumn),
                        const SizedBox(height: 8),
                        Expanded(flex: 58, child: pillarsColumn),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _EcoRetroPillarCard extends StatelessWidget {
  final RsRetroPalette retro;
  final IconData icon;
  final String title;
  final String liveTag;
  final double score;
  final double instantScore;
  final bool available;
  final bool isDrivingNow;
  final bool alertInverted;
  final bool highlightPositive;

  const _EcoRetroPillarCard({
    required this.retro,
    required this.icon,
    required this.title,
    required this.liveTag,
    required this.score,
    required this.instantScore,
    required this.available,
    required this.isDrivingNow,
    this.alertInverted = false,
    this.highlightPositive = false,
  });

  @override
  Widget build(BuildContext context) {
    final leaves = available ? DrivingEcoState.leavesForScore(score) : 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardH = constraints.maxHeight;
        final padV = (cardH * 0.08).clamp(4.0, 10.0);
        final padH = (cardH * 0.12).clamp(9.0, 14.0);
        final titleSize = (cardH * 0.22).clamp(14.0, 21.0);
        final chipSize = (cardH * 0.145).clamp(11.0, 15.0);
        final leafSize = (cardH * 0.19).clamp(13.0, 21.0);
        final scoreSize = (cardH * 0.34).clamp(20.0, 34.0);
        final barH = (cardH * 0.28).clamp(18.0, 32.0);
        final gap = (cardH * 0.06).clamp(3.0, 7.0);

        return Container(
          padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
          decoration: BoxDecoration(
            color: retro.panel,
            border: Border.all(
              color: (alertInverted || highlightPositive)
                  ? retro.ink
                  : retro.ink.withValues(alpha: 0.85),
              width: (alertInverted || highlightPositive) ? 2.0 : 1.4,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: (cardH * 0.27).clamp(18.0, 30.0),
                      color: retro.ink,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                title,
                                style: AppTheme.rsMatrixStyle(
                                  fontSize: titleSize,
                                  color: retro.ink,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: alertInverted
                                      ? retro.inverseBg
                                      : retro.bg,
                                  border: Border.all(
                                    color: (alertInverted || highlightPositive)
                                        ? retro.ink
                                        : retro.line,
                                    width: 1.1,
                                  ),
                                ),
                                child: Text(
                                  liveTag,
                                  style: AppTheme.rsMatrixStyle(
                                    fontSize: chipSize,
                                    color: alertInverted
                                        ? retro.inverseFg
                                        : (highlightPositive
                                            ? retro.ink
                                            : retro.muted),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          for (var i = 0; i < 5; i++)
                            Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: Icon(
                                Icons.eco_rounded,
                                size: leafSize,
                                color: i < leaves
                                    ? retro.ink
                                    : retro.line.withValues(alpha: 0.38),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                available ? '${score.round()}' : '--',
                                style: rsReadingTextStyle(
                                  retro,
                                  fontSize: scoreSize,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '/100',
                                style: AppTheme.rsMatrixStyle(
                                  fontSize:
                                      (scoreSize * 0.45).clamp(11.0, 15.0),
                                  color: retro.muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: gap),
              RsHorizontalBarGauge(
                value: available ? score : null,
                tripAverage: available && isDrivingNow ? instantScore : null,
                minScale: 0.0,
                maxScale: 100.0,
                available: available,
                height: barH,
              ),
            ],
          ),
        );
      },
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
                          style: AppTheme.rsMatrixStyle(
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
                  builder: (_, r, metric, eval) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            metric.localizedLabel(l10n).toUpperCase(),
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

    final rightPanelMode = ref.watch(rsInstrumentsRightPanelProvider);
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
          Row(
            children: [
              Expanded(
                child: Text(
                  switch (rightPanelMode) {
                    RsInstrumentsRightPanel.miniMap =>
                      l10n.pick('MINI MAPA GPS', 'GPS MINI MAP'),
                    RsInstrumentsRightPanel.turnByTurn => 'TURN-BY-TURN',
                    RsInstrumentsRightPanel.gForces =>
                      l10n.pick('FUERZAS G', 'G FORCES'),
                  },
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.rsMatrixStyle(fontSize: 16, color: retro.ink),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                key: const ValueKey<String>('rs_right_panel_swap_button'),
                onTap: () {
                  ref.read(tactileSoundProvider.notifier).playTap();
                  ref.read(rsInstrumentsRightPanelProvider.notifier).toggle();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: retro.inverseBg,
                    border: Border.all(color: retro.ink, width: 1.2),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 14,
                        color: retro.inverseFg,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        switch (rightPanelMode) {
                          RsInstrumentsRightPanel.gForces =>
                            l10n.pick('MAPA', 'MAP'),
                          RsInstrumentsRightPanel.miniMap => 'TBT',
                          RsInstrumentsRightPanel.turnByTurn => 'G',
                        },
                        style: AppTheme.rsMatrixStyle(
                          fontSize: 11,
                          color: retro.inverseFg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (rightPanelMode == RsInstrumentsRightPanel.miniMap)
            const Expanded(
              child: TrackMapScreen(isMiniLiveMap: true),
            )
          else if (rightPanelMode == RsInstrumentsRightPanel.turnByTurn)
            const Expanded(
              child: AaAnimatedTurnByTurnView(
                compact: true,
                showOpenHeadunitButton: false,
              ),
            )
          else ...[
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
          ],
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
                maxScale: (metric == RsMetricId.rpm && dynamicMax != null)
                    ? dynamicMax
                    : metric.maxScale,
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
                    avgAbs: metric == RsMetricId.forwardG
                        ? (trip.forwardG.samples > 0
                            ? trip.forwardG.averageAbs.toStringAsFixed(2)
                            : '--')
                        : (eval.tripAverage?.toStringAsFixed(metric.digits) ??
                            '--'),
                    peak: metric == RsMetricId.forwardG
                        ? (trip.forwardG.samples > 0
                            ? trip.forwardG.peakAbs.toStringAsFixed(2)
                            : '--')
                        : (eval.tripPeak?.toStringAsFixed(metric.digits) ??
                            '--'),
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
                    avgAbs: metric == RsMetricId.lateralG
                        ? (trip.lateralG.samples > 0
                            ? trip.lateralG.averageAbs.toStringAsFixed(2)
                            : '--')
                        : (eval.tripAverage?.toStringAsFixed(metric.digits) ??
                            '--'),
                    peak: metric == RsMetricId.lateralG
                        ? (trip.lateralG.samples > 0
                            ? trip.lateralG.peakAbs.toStringAsFixed(2)
                            : '--')
                        : (eval.tripPeak?.toStringAsFixed(metric.digits) ??
                            '--'),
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
                    avgAbs: metric == RsMetricId.verticalG
                        ? (trip.verticalG.samples > 0
                            ? trip.verticalG.averageAbs.toStringAsFixed(2)
                            : '--')
                        : (eval.tripAverage?.toStringAsFixed(metric.digits) ??
                            '--'),
                    peak: metric == RsMetricId.verticalG
                        ? (trip.verticalG.samples > 0
                            ? trip.verticalG.peakAbs.toStringAsFixed(2)
                            : '--')
                        : (eval.tripPeak?.toStringAsFixed(metric.digits) ??
                            '--'),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              height: 36,
              child: RsActionButton(
                label: l10n.pick('← INSTRUMENTOS', '← BACK'),
                fontSize: 13,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                onPressed: () =>
                    ref.read(rsGForcesOverlayOpenProvider.notifier).close(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.pick(
                  'FUERZAS G · SENSORES INERCIALES',
                  'G FORCES · INERTIAL SENSORS',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.rsMatrixStyle(fontSize: 14, color: retro.ink),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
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
          ),
        ),
      ],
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
                    onChangeEnd: (_) => TactileSoundHook.playTap(),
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
                  label: l10n.pick('ARMAR', 'ARM'),
                  fontSize: 13.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  active: sprint.phase == ZeroToHundredPhase.armedReady,
                  onPressed: sprint.liveSpeedKmh <=
                          ZeroToHundredSprintNotifier.armStopThresholdKmh
                      ? sprintNotifier.armManually
                      : null,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('REINICIAR', 'CANCEL'),
                  fontSize: 13.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  onPressed: sprint.phase == ZeroToHundredPhase.running ||
                          sprint.phase == ZeroToHundredPhase.completed
                      ? sprintNotifier.resetSprint
                      : null,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('ABRIR FUERZAS G', 'OPEN G FORCES'),
                  fontSize: 13.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  onPressed: () =>
                      ref.read(rsGForcesOverlayOpenProvider.notifier).open(),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: RsActionButton(
                  label: l10n.pick('CONFIG. RACE', 'RACE SETUP'),
                  fontSize: 13.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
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
