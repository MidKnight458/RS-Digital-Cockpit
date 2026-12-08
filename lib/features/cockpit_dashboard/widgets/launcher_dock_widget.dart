import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../onboarding/onboarding_provider.dart';
import '../../settings/models/app_settings_models.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../splash/rs_splash_screen.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/cabin_audio_alert_service.dart';
import '../../telemetry/services/elm327_service.dart';

/// Apartados principales centrados en la barra inferior:
/// COCKPIT, MULTIMEDIA, BLACKBOX, TRACK, GARAGE, ECU, AJUSTES
enum CockpitSectionTab {
  cockpitHud('COCKPIT', Icons.speed_rounded),
  multimediaHub('MULTIMEDIA', Icons.headphones_rounded),
  blackboxCloud('BLACKBOX', Icons.cloud_done_rounded),
  trackMapGps('TRACK', Icons.map_rounded),
  digitalGarage('GARAGE', Icons.garage_rounded),
  ecuDiagnostics('ECU', Icons.memory_rounded),
  settingsHub('AJUSTES', Icons.settings_rounded);

  final String label;
  final IconData icon;
  const CockpitSectionTab(this.label, this.icon);
}

class CockpitTabNotifier extends Notifier<CockpitSectionTab> {
  @override
  CockpitSectionTab build() => CockpitSectionTab.cockpitHud;

  void selectTab(CockpitSectionTab tab) => state = tab;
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
/// - Centro: las 7 pestañas con indicador OBD en vivo en `ECU`.
/// - Derecha (pantallas anchas): silenciar alertas y reloj de cabina.
class LauncherDockWidget extends ConsumerWidget {
  final VoidCallback? onOpenAppsDrawer;

  const LauncherDockWidget({
    super.key,
    this.onOpenAppsDrawer,
  });

  double _measureFullTabsWidth(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    var totalWidth = 0.0;
    for (final tab in CockpitSectionTab.values) {
      final painter = TextPainter(
        text: TextSpan(
          text: tab.label,
          style: AppTheme.renaultSportHeaderStyle(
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
    return totalWidth + 16.0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(cockpitTabProvider);
    final tabNotifier = ref.read(cockpitTabProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fullTabsWidth = _measureFullTabsWidth(context);

    return LayoutBuilder(
      builder: (context, outerConstraints) {
        final showRightCluster = outerConstraints.maxWidth >= 860;

        return Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: outerConstraints.maxWidth < 600 ? 6 : 10,
            vertical: 7,
          ),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF141820) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? RenaultSportPalette.speedlineCardBorder
                  : RenaultSportPalette.daylightBorder,
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              // 1. Botón Car Launcher / Apps Favoritas
              if (onOpenAppsDrawer != null) ...[
                Tooltip(
                  message: 'Apps favoritas / Car Launcher',
                  child: InkWell(
                    onTap: onOpenAppsDrawer,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Icon(
                        Icons.apps_rounded,
                        size: 20,
                        color: primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],

              // 2. Pestañas centradas (texto+icono si cabe, solo icono si es angosto)
              Expanded(
                child: LayoutBuilder(
                  builder: (context, centerConstraints) {
                    final useIconOnlyMode =
                        fullTabsWidth > centerConstraints.maxWidth;

                    if (useIconOnlyMode) {
                      return Row(
                        children: CockpitSectionTab.values.map((tab) {
                          final selected = tab == activeTab;
                          final fgColor = selected
                              ? (isDark ? Colors.black : Colors.white)
                              : Theme.of(context).colorScheme.onSurface;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2.5),
                              child: Tooltip(
                                message: tab.label,
                                child: InkWell(
                                  onTap: () => tabNotifier.selectTab(tab),
                                  borderRadius: BorderRadius.circular(10),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: selected
                                            ? primary
                                            : (isDark
                                                ? Colors.white12
                                                : Colors.black12),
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
                        children: CockpitSectionTab.values.map((tab) {
                          final selected = tab == activeTab;
                          final fgColor = selected
                              ? (isDark ? Colors.black : Colors.white)
                              : Theme.of(context).colorScheme.onSurface;
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              onTap: () => tabNotifier.selectTab(tab),
                              borderRadius: BorderRadius.circular(10),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      selected ? primary : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? primary
                                        : (isDark
                                            ? Colors.white12
                                            : Colors.black12),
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
                                      tab.label,
                                      style: AppTheme.renaultSportHeaderStyle(
                                        fontSize: 12.0,
                                        color: fgColor,
                                      ),
                                    ),
                                    if (tab ==
                                        CockpitSectionTab.ecuDiagnostics) ...[
                                      const SizedBox(width: 5),
                                      const _DockEcuStatusDot(),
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

              // 3. Bloque derecho en pantallas anchas: Silenciar alertas + Reloj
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

    final Color dotColor;
    if (!ecuEnabled) {
      dotColor = Colors.grey;
    } else if (mode == ObdConnectionMode.trackSimulator ||
        linkStatus == ObdLinkStatus.connectedEcuReady) {
      dotColor = RenaultSportPalette.oemShiftGreen;
    } else if (linkStatus == ObdLinkStatus.adapterConnectedEcuWaiting) {
      dotColor = RenaultSportPalette.coldEngineAmber;
    } else {
      dotColor = RenaultSportPalette.siriusLiquidYellow;
    }

    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: dotColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black54, width: 0.8),
      ),
    );
  }
}

class _DockAudioMuteButton extends ConsumerWidget {
  const _DockAudioMuteButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      cabinAudioAlertProvider.select((s) => s.enabled),
    );
    final primary = Theme.of(context).colorScheme.primary;
    return Tooltip(
      message:
          enabled ? 'Silenciar alertas de cabina' : 'Activar alertas de cabina',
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
