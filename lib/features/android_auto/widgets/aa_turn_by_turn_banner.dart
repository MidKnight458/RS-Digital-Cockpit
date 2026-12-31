import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../../rs_monitor/screens/rs_monitor_workspace.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../../settings/models/app_settings_models.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../models/open_headunit_models.dart';
import '../providers/open_headunit_provider.dart';
import 'aa_animated_tbt_widget.dart';

/// Franja compacta animada Turn-by-Turn alimentada por `NAVIGATION_UPDATE` de Open Headunit.
/// Se oculta automáticamente cuando la vista o tarjeta Turn-by-Turn ya está visible.
class AaTurnByTurnBanner extends ConsumerWidget {
  const AaTurnByTurnBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final showHud = ref.watch(
      appSettingsProvider.select((s) => s.openHeadunit.showTurnByTurnHud),
    );
    final cockpitLayout = ref.watch(
      appSettingsProvider.select((s) => s.cockpitLayout),
    );
    final reduceGpuEffects = ref.watch(
      appSettingsProvider.select((s) => s.effectiveDisableHeavyEffects),
    );
    final uiStyle = ref.watch(cockpitUiStyleProvider);
    final rsRightPanel = ref.watch(rsInstrumentsRightPanelProvider);
    final activeTab = ref.watch(cockpitTabProvider);
    final ohuState = ref.watch(openHeadunitProvider);
    final nav = ohuState.navigation;

    final tbtAlreadyOnScreen = activeTab == CockpitSectionTab.androidAuto ||
        (activeTab == CockpitSectionTab.cockpitHud &&
            (uiStyle.isRetroRs
                ? rsRightPanel == RsInstrumentsRightPanel.turnByTurn
                : cockpitLayout.containsCard(CockpitCardType.turnByTurn)));

    if (!showHud ||
        !nav.hasActiveGuidance ||
        ohuState.navBannerDismissed ||
        tbtAlreadyOnScreen) {
      return const SizedBox.shrink();
    }

    final retro = RsRetroPalette.maybeOf(context);
    final theme = Theme.of(context);
    final isUrgent = nav.distanceMeters >= 0 && nav.distanceMeters <= 150;
    final primary = isUrgent
        ? (retro?.accent ?? RenaultSportPalette.revLimiterRed)
        : (retro?.accent ?? theme.colorScheme.primary);
    final isDark = theme.brightness == Brightness.dark;
    final isWide = MediaQuery.sizeOf(context).width >= 640;

    final totalDist = nav.formattedTotalDistance;
    final remainingTime = nav.formattedRemainingTime;
    final primaryTitle = nav.road.isNotEmpty
        ? nav.road
        : (nav.actionText.isNotEmpty ? nav.actionText : nav.destination);
    final subParts = <String>[
      if (nav.actionText.isNotEmpty && nav.actionText != primaryTitle)
        nav.actionText,
      if (nav.destination.isNotEmpty && nav.destination != primaryTitle)
        nav.destination,
    ];
    final subtitleText = subParts.join(' · ');

    final bgColor = retro != null
        ? retro.panel
        : (isDark ? const Color(0xFF161C24) : primary.withValues(alpha: 0.08));
    final borderColor =
        isUrgent ? primary : (retro?.ink ?? primary.withValues(alpha: 0.55));
    final inkColor = retro?.ink ?? theme.colorScheme.onSurface;
    final mutedColor = retro?.muted ?? RenaultSportPalette.subtleText(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        key: const ValueKey<String>('aa_tbt_banner'),
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(12),
          side: BorderSide(
            color: borderColor,
            width: retro != null ? 1.8 : 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            TactileSoundHook.playTap();
            ref.read(openHeadunitProvider.notifier).raiseProjection();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: retro != null
                          ? retro.inverseBg
                          : primary.withValues(alpha: 0.16),
                      borderRadius: retro != null
                          ? BorderRadius.zero
                          : BorderRadius.circular(8),
                      border: retro != null
                          ? Border.all(color: retro.ink, width: 1.2)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: AaAnimatedManeuverArrow(
                      nextEventType: nav.nextEventType,
                      turnSide: nav.turnSide,
                      turnNumber: nav.turnNumber,
                      turnAngle: nav.turnAngle,
                      active: true,
                      urgent: isUrgent,
                      size: 28,
                      color: retro != null ? retro.inverseFg : primary,
                      secondaryColor: retro != null
                          ? retro.inverseFg.withValues(alpha: 0.35)
                          : primary.withValues(alpha: 0.30),
                      isRetro: retro != null,
                      reduceGpuEffects: reduceGpuEffects,
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (nav.distanceMeters >= 0) ...[
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: nav.distanceMeters.toDouble()),
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      builder: (_, val, __) {
                        final formatted =
                            OpenHeadunitNavGuidance.formatDistance(
                          val.round(),
                        );
                        return Text(
                          retro != null ? formatted.toUpperCase() : formatted,
                          style: retro != null
                              ? AppTheme.rsMatrixStyle(
                                  fontSize: 15,
                                  color: isUrgent ? retro.accent : retro.ink,
                                )
                              : AppTheme.telemetryNumericStyle(
                                  fontSize: 15,
                                  color: primary,
                                  fontWeight: FontWeight.w800,
                                ),
                        );
                      },
                    ),
                    if (nav.formattedNextTime.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(
                        retro != null
                            ? nav.formattedNextTime.toUpperCase()
                            : nav.formattedNextTime,
                        style: retro != null
                            ? AppTheme.rsMatrixStyle(
                                fontSize: 10.5,
                                color: mutedColor,
                              )
                            : AppTheme.telemetryNumericStyle(
                                fontSize: 11,
                                color: mutedColor,
                              ),
                      ),
                    ],
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          retro != null
                              ? primaryTitle.toUpperCase()
                              : primaryTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: retro != null
                              ? AppTheme.rsMatrixStyle(
                                  fontSize: 12.5,
                                  color: inkColor,
                                )
                              : TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: inkColor,
                                ),
                        ),
                        if (subtitleText.isNotEmpty)
                          Text(
                            retro != null
                                ? subtitleText.toUpperCase()
                                : subtitleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: retro != null
                                ? AppTheme.rsMatrixStyle(
                                    fontSize: 10,
                                    color: mutedColor,
                                  )
                                : TextStyle(
                                    fontSize: 11,
                                    color: mutedColor,
                                  ),
                          ),
                      ],
                    ),
                  ),
                  if (isWide &&
                      (totalDist.isNotEmpty || remainingTime.isNotEmpty)) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: retro != null
                            ? retro.bg
                            : RenaultSportPalette.cardInsetBg(context),
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(8),
                        border: Border.all(
                          color: retro?.line ?? theme.dividerColor,
                        ),
                      ),
                      child: Text(
                        <String>[
                          if (remainingTime.isNotEmpty) remainingTime,
                          if (totalDist.isNotEmpty) totalDist,
                        ].join(' · '),
                        style: retro != null
                            ? AppTheme.rsMatrixStyle(
                                fontSize: 10.5,
                                color: retro.ink,
                              )
                            : AppTheme.telemetryNumericStyle(
                                fontSize: 11.5,
                                color: inkColor,
                              ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  IconButton(
                    key: const ValueKey<String>('aa_tbt_dismiss_button'),
                    tooltip: l10n.pick(
                      'Ocultar indicación',
                      'Dismiss guidance',
                    ),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      TactileSoundHook.playTap();
                      ref
                          .read(openHeadunitProvider.notifier)
                          .dismissNavBanner();
                    },
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: mutedColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
