import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../android_auto/models/open_headunit_models.dart';
import '../../android_auto/providers/open_headunit_provider.dart';
import '../../onboarding/onboarding_provider.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../../settings/models/app_settings_models.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../splash/rs_splash_screen.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/cabin_audio_alert_service.dart';
import '../../telemetry/services/elm327_service.dart';

/// Apartados principales centrados en la barra inferior:
/// COCKPIT, MULTIMEDIA, A. AUTO, TRACK, GARAGE, ECU, BLACKBOX, AJUSTES
enum CockpitSectionTab {
  cockpitHud('COCKPIT', Icons.speed_rounded),
  multimediaHub('MULTIMEDIA', Icons.headphones_rounded),
  androidAuto('A. AUTO', Icons.directions_car_filled_rounded),
  trackMapGps('TRACK', Icons.map_rounded),
  digitalGarage('GARAGE', Icons.garage_rounded),
  ecuDiagnostics('ECU', Icons.memory_rounded),
  blackboxCloud('BLACKBOX', Icons.cloud_done_rounded),
  settingsHub('AJUSTES', Icons.settings_rounded);

  final String label;
  final IconData icon;
  const CockpitSectionTab(this.label, this.icon);

  String localizedLabel(AppL10n l10n) => switch (this) {
        CockpitSectionTab.cockpitHud => 'COCKPIT',
        CockpitSectionTab.multimediaHub => 'MULTIMEDIA',
        CockpitSectionTab.androidAuto => 'A. AUTO',
        CockpitSectionTab.trackMapGps => 'TRACK',
        CockpitSectionTab.digitalGarage => 'GARAGE',
        CockpitSectionTab.ecuDiagnostics => 'ECU',
        CockpitSectionTab.blackboxCloud => 'BLACKBOX',
        CockpitSectionTab.settingsHub => l10n.pick('AJUSTES', 'SETTINGS'),
      };
}

class CockpitTabNotifier extends Notifier<CockpitSectionTab> {
  final List<CockpitSectionTab> _history = <CockpitSectionTab>[];

  @override
  CockpitSectionTab build() => CockpitSectionTab.cockpitHud;

  void _resetSettingsNavigation() {
    ref.read(settingsMobileDetailOpenProvider.notifier).setOpen(false);
    ref
        .read(selectedSettingsCategoryProvider.notifier)
        .select(SettingsCategory.accountUpdates);
  }

  void selectTab(
    CockpitSectionTab tab, {
    bool resetSettingsOnExitOrReselect = true,
  }) {
    final leavingSettings =
        state == CockpitSectionTab.settingsHub && tab != state;
    final enteringSettingsDirectly =
        tab == CockpitSectionTab.settingsHub && resetSettingsOnExitOrReselect;

    if (resetSettingsOnExitOrReselect &&
        (leavingSettings || enteringSettingsDirectly)) {
      _resetSettingsNavigation();
    }

    if (tab == state) return;

    if (tab == CockpitSectionTab.cockpitHud) {
      _history.clear();
    } else {
      if (_history.isEmpty || _history.last != state) {
        _history.add(state);
        if (_history.length > 12) {
          _history.removeAt(0);
        }
      }
    }
    state = tab;
  }

  /// Abre un submenú específico de Ajustes (desde accesos directos fuera del dock).
  void openSettingsCategory(SettingsCategory category) {
    ref.read(selectedSettingsCategoryProvider.notifier).select(category);
    ref.read(settingsMobileDetailOpenProvider.notifier).setOpen(true);
    selectTab(
      CockpitSectionTab.settingsHub,
      resetSettingsOnExitOrReselect: false,
    );
  }

  /// Gestiona el botón Atrás del sistema entre pestañas.
  /// Devuelve `true` si se navegó hacia atrás, o `false` si ya está en Cockpit raíz.
  bool handleBackNavigation() {
    if (_history.isNotEmpty) {
      final previous = _history.removeLast();
      if (state == CockpitSectionTab.settingsHub &&
          previous != CockpitSectionTab.settingsHub) {
        _resetSettingsNavigation();
      }
      state = previous;
      return true;
    }
    if (state != CockpitSectionTab.cockpitHud) {
      if (state == CockpitSectionTab.settingsHub) {
        _resetSettingsNavigation();
      }
      state = CockpitSectionTab.cockpitHud;
      return true;
    }
    return false;
  }
}

final cockpitTabProvider =
    NotifierProvider<CockpitTabNotifier, CockpitSectionTab>(
  CockpitTabNotifier.new,
);

/// Controla FLAG_KEEP_SCREEN_ON en Android según la preferencia del usuario.
class ScreenWakeLockNotifier extends Notifier<bool> {
  static const MethodChannel _channel =
      MethodChannel('com.renaultsport.clio172/launcher');

  bool? _lastApplied;

  @override
  bool build() {
    final splashReady = ref.watch(splashBootProvider.select((s) => s.isReady));
    final onboardingCompleted =
        ref.watch(onboardingProvider.select((s) => s.isCompleted));
    final activeTab = ref.watch(cockpitTabProvider);
    final keepMode = ref.watch(
      appSettingsProvider.select((s) => s.keepScreenOnMode),
    );

    final bool modeAllowsKeepOn = switch (keepMode) {
      KeepScreenOnMode.always => true,
      KeepScreenOnMode.systemDefault => false,
      KeepScreenOnMode.cockpitMediaEcu =>
        activeTab == CockpitSectionTab.cockpitHud ||
            activeTab == CockpitSectionTab.multimediaHub ||
            activeTab == CockpitSectionTab.androidAuto ||
            activeTab == CockpitSectionTab.ecuDiagnostics,
    };

    final shouldKeepOn = splashReady && onboardingCompleted && modeAllowsKeepOn;

    if (_lastApplied != shouldKeepOn) {
      _lastApplied = shouldKeepOn;
      _applyWakeLock(shouldKeepOn);
    }

    return shouldKeepOn;
  }

  Future<void> _applyWakeLock(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>(
        'setKeepScreenOn',
        <String, dynamic>{'enabled': enabled},
      );
    } catch (_) {}
  }
}

final screenWakeLockProvider = NotifierProvider<ScreenWakeLockNotifier, bool>(
  ScreenWakeLockNotifier.new,
);

/// Barra inferior unificada para **RS Digital Cockpit**:
/// - Izquierda: acceso rápido al cajón de apps (Car Launcher).
/// - Centro: pestañas principales (`COCKPIT`, `MULTIMEDIA`, `A. AUTO` opcional, `TRACK`, `GARAGE`, `ECU`, `BLACKBOX`, `AJUSTES`).
/// - Derecha (pantallas anchas): silenciar alertas y reloj de cabina.
class LauncherDockWidget extends ConsumerWidget {
  final VoidCallback? onOpenAppsDrawer;

  const LauncherDockWidget({
    super.key,
    this.onOpenAppsDrawer,
  });

  double _measureFullTabsWidth(
    BuildContext context,
    AppL10n l10n,
    RsRetroPalette? retro,
    List<CockpitSectionTab> tabs,
  ) {
    final textScaler = MediaQuery.textScalerOf(context);
    var totalWidth = 0.0;
    for (final tab in tabs) {
      final painter = TextPainter(
        text: TextSpan(
          text: tab.localizedLabel(l10n),
          style: retro != null
              ? AppTheme.rsMatrixStyle(fontSize: 13.0, color: retro.chromeInk)
              : AppTheme.renaultSportHeaderStyle(
                  fontSize: 12.0,
                  color: Colors.white,
                ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();

      // margen horizontal (6) + borde (2) + padding (24) + icono (16) + espacio (5) + texto
      totalWidth += 6.0 + 2.0 + 24.0 + 16.0 + 5.0 + painter.width;
    }
    return totalWidth + 18.0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final activeTab = ref.watch(cockpitTabProvider);
    final tabNotifier = ref.read(cockpitTabProvider.notifier);
    final retro = RsRetroPalette.maybeOf(context);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showAndroidAutoTab = ref.watch(
      appSettingsProvider.select((s) => s.openHeadunit.showDockTab),
    );
    final visibleTabs = CockpitSectionTab.values
        .where((t) => t != CockpitSectionTab.androidAuto || showAndroidAutoTab)
        .toList(growable: false);
    final fullTabsWidth =
        _measureFullTabsWidth(context, l10n, retro, visibleTabs);

    return LayoutBuilder(
      builder: (context, outerConstraints) {
        final showRightCluster =
            outerConstraints.maxWidth >= 860 && retro == null;

        final dockRadius =
            retro != null ? BorderRadius.zero : BorderRadius.circular(16);
        final itemRadius =
            retro != null ? BorderRadius.zero : BorderRadius.circular(10);
        final dockBg = retro != null
            ? retro.chromeBg
            : (isDark ? const Color(0xFF141820) : Colors.white);
        final dockBorder = retro != null
            ? retro.chromeLine
            : (isDark
                ? RenaultSportPalette.speedlineCardBorder
                : RenaultSportPalette.daylightBorder);
        final retroActiveBg = retro != null ? retro.inverseBg : primary;
        final retroActiveFg = retro != null
            ? retro.inverseFg
            : (isDark ? Colors.black : Colors.white);
        const retroInactiveBg = Colors.transparent;
        final retroInactiveFg = retro != null
            ? retro.chromeInk
            : Theme.of(context).colorScheme.onSurface;
        final retroBorderColor = retro != null ? retro.ink : primary;

        return Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: outerConstraints.maxWidth < 600 ? 6 : 10,
            vertical: retro != null ? 5 : 7,
          ),
          decoration: BoxDecoration(
            color: dockBg,
            borderRadius: dockRadius,
            border: Border.all(
              color: dockBorder,
              width: retro != null ? 1.5 : 1.2,
            ),
          ),
          child: Row(
            children: [
              // 1. Botón Car Launcher / Apps Favoritas (visible en RS Moderno y R.S. Monitor)
              if (onOpenAppsDrawer != null) ...[
                Tooltip(
                  message: l10n.pick(
                    'Apps favoritas / Car Launcher',
                    'Favorite apps / Car Launcher',
                  ),
                  child: InkWell(
                    onTap: () {
                      ref.read(tactileSoundProvider.notifier).playTap();
                      onOpenAppsDrawer!();
                    },
                    borderRadius: itemRadius,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: retro != null
                            ? retro.panel
                            : primary.withValues(alpha: 0.14),
                        borderRadius: itemRadius,
                        border: Border.all(
                          color: retro != null
                              ? retro.ink
                              : primary.withValues(alpha: 0.45),
                          width: retro != null ? 1.5 : 1.0,
                        ),
                      ),
                      child: Icon(
                        Icons.apps_rounded,
                        size: 20,
                        color: retro != null ? retro.chromeInk : primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],

              // 2. Tus 7 pestañas originales (texto+icono si cabe, solo icono si es angosto)
              Expanded(
                child: LayoutBuilder(
                  builder: (context, centerConstraints) {
                    final useIconOnlyMode =
                        fullTabsWidth > centerConstraints.maxWidth;

                    if (useIconOnlyMode) {
                      return Row(
                        children: visibleTabs.map((tab) {
                          final selected = tab == activeTab;
                          final fgColor =
                              selected ? retroActiveFg : retroInactiveFg;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2.5),
                              child: Tooltip(
                                message: tab.localizedLabel(l10n),
                                child: InkWell(
                                  onTap: () {
                                    ref
                                        .read(tactileSoundProvider.notifier)
                                        .playTap();
                                    tabNotifier.selectTab(tab);
                                  },
                                  borderRadius: itemRadius,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 140),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? retroActiveBg
                                          : retroInactiveBg,
                                      borderRadius: itemRadius,
                                      border: Border.all(
                                        width: retro != null ? 1.8 : 1.0,
                                        color: retro != null
                                            ? (selected
                                                ? retroActiveBg
                                                : retroBorderColor)
                                            : (selected
                                                ? primary
                                                : (isDark
                                                    ? Colors.white12
                                                    : Colors.black12)),
                                      ),
                                    ),
                                    child: Center(
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Icon(
                                            tab.icon,
                                            size: 20,
                                            color: fgColor,
                                          ),
                                          if (tab ==
                                              CockpitSectionTab.ecuDiagnostics)
                                            const Positioned(
                                              top: -3,
                                              right: -5,
                                              child: _DockEcuStatusDot(),
                                            )
                                          else if (tab ==
                                              CockpitSectionTab.androidAuto)
                                            const Positioned(
                                              top: -3,
                                              right: -5,
                                              child:
                                                  _DockAndroidAutoStatusDot(),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    }

                    return Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: visibleTabs.map((tab) {
                          final selected = tab == activeTab;
                          final fgColor =
                              selected ? retroActiveFg : retroInactiveFg;
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              onTap: () {
                                ref
                                    .read(tactileSoundProvider.notifier)
                                    .playTap();
                                tabNotifier.selectTab(tab);
                              },
                              borderRadius: itemRadius,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? retroActiveBg
                                      : retroInactiveBg,
                                  borderRadius: itemRadius,
                                  border: Border.all(
                                    width: retro != null ? 1.8 : 1.0,
                                    color: retro != null
                                        ? (selected
                                            ? retroActiveBg
                                            : retroBorderColor)
                                        : (selected
                                            ? primary
                                            : (isDark
                                                ? Colors.white12
                                                : Colors.black12)),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      tab.icon,
                                      size: 16,
                                      color: fgColor,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      tab.localizedLabel(l10n),
                                      style: retro != null
                                          ? AppTheme.rsMatrixStyle(
                                              fontSize: 13.0,
                                              color: fgColor,
                                            )
                                          : AppTheme.renaultSportHeaderStyle(
                                              fontSize: 12.0,
                                              color: fgColor,
                                            ),
                                    ),
                                    if (tab ==
                                        CockpitSectionTab.ecuDiagnostics) ...[
                                      const SizedBox(width: 5),
                                      const _DockEcuStatusDot(),
                                    ] else if (tab ==
                                        CockpitSectionTab.androidAuto) ...[
                                      const _DockAndroidAutoStatusDot(
                                        inlineSpacing: true,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
              ),

              // 3. Bloque derecho en pantallas anchas (solo modo moderno)
              if (showRightCluster) ...[
                const SizedBox(width: 6),
                const _DockAudioMuteButton(),
                const SizedBox(width: 6),
                const _DockClockBadge(),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DockEcuStatusDot extends ConsumerWidget {
  const _DockEcuStatusDot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ecuEnabled = ref.watch(
      obdConnectionModeProvider.select((s) => s.ecuEnabled),
    );
    final mode = ref.watch(
      obdConnectionModeProvider.select((s) => s.mode),
    );
    final linkStatus = ref.watch(
      obdConnectionModeProvider.select((s) => s.linkStatus),
    );

    final retro = RsRetroPalette.maybeOf(context);
    final Color dotColor;
    if (!ecuEnabled) {
      dotColor = Colors.grey;
    } else if (mode == ObdConnectionMode.trackSimulator ||
        linkStatus == ObdLinkStatus.connectedEcuReady) {
      dotColor = RenaultSportPalette.shiftGreen(context);
    } else {
      dotColor = RenaultSportPalette.accentGold(context);
    }

    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: dotColor,
        shape: retro != null ? BoxShape.rectangle : BoxShape.circle,
        border: Border.all(color: Colors.black54, width: 0.8),
      ),
    );
  }
}

class _DockAndroidAutoStatusDot extends ConsumerWidget {
  final bool inlineSpacing;

  const _DockAndroidAutoStatusDot({this.inlineSpacing = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(
      openHeadunitProvider.select(
        (s) => s.isInstalled
            ? s.session.phase
            : OpenHeadunitSessionPhase.disconnected,
      ),
    );
    final Color? dotColor = switch (phase) {
      OpenHeadunitSessionPhase.projecting ||
      OpenHeadunitSessionPhase.connected =>
        RenaultSportPalette.shiftGreen(context),
      OpenHeadunitSessionPhase.connecting =>
        RenaultSportPalette.accentGold(context),
      OpenHeadunitSessionPhase.disconnected ||
      OpenHeadunitSessionPhase.failed =>
        null,
    };
    if (dotColor == null) return const SizedBox.shrink();

    final retro = RsRetroPalette.maybeOf(context);
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: dotColor,
        shape: retro != null ? BoxShape.rectangle : BoxShape.circle,
        border: Border.all(color: Colors.black54, width: 0.8),
      ),
    );
    if (!inlineSpacing) return dot;
    return Padding(
      padding: const EdgeInsets.only(left: 5),
      child: dot,
    );
  }
}

class _DockAudioMuteButton extends ConsumerWidget {
  const _DockAudioMuteButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final enabled = ref.watch(
      cabinAudioAlertProvider.select((s) => s.enabled),
    );
    final primary = Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: enabled
          ? l10n.pick('Silenciar alertas de cabina', 'Mute cabin alerts')
          : l10n.pick('Activar alertas de cabina', 'Enable cabin alerts'),
      child: InkWell(
        onTap: () => ref.read(cabinAudioAlertProvider.notifier).toggleMute(),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: (enabled ? primary : Colors.grey).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: (enabled ? primary : Colors.grey).withValues(alpha: 0.45),
            ),
          ),
          child: Icon(
            enabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            size: 18,
            color: enabled ? primary : Colors.grey,
          ),
        ),
      ),
    );
  }
}

class _DockClockBadge extends StatefulWidget {
  const _DockClockBadge();

  @override
  State<_DockClockBadge> createState() => _DockClockBadgeState();
}

class _DockClockBadgeState extends State<_DockClockBadge> {
  late Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      final next = DateTime.now();
      if (mounted && (next.minute != _now.minute || next.hour != _now.hour)) {
        setState(() => _now = next);
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101319) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? Colors.white12 : Colors.black12,
        ),
      ),
      child: Text(
        '$hh:$mm',
        style: AppTheme.telemetryNumericStyle(
          fontSize: 13,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
