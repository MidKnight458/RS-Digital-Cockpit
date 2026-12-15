import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/rs_driving_eco_provider.dart';
import '../services/tactile_sound_service.dart';

/// Panel estilo **RS Moderno** para **Driving Eco** dentro del clúster deslizable.
class DrivingEcoModernPanel extends ConsumerWidget {
  const DrivingEcoModernPanel({super.key});

  Color _scoreColor(BuildContext context, double score, bool available) {
    if (!available) return RenaultSportPalette.subtleText(context);
    if (score >= 75.0) return RenaultSportPalette.shiftGreen(context);
    if (score >= 50.0) return RenaultSportPalette.accentGold(context);
    return Theme.of(context).colorScheme.error;
  }

  Color _ratioColor(BuildContext context, double ratio) {
    if (ratio >= 0.72) return RenaultSportPalette.shiftGreen(context);
    if (ratio >= 0.48) return RenaultSportPalette.accentGold(context);
    return Theme.of(context).colorScheme.error;
  }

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
    final eco = ref.watch(drivingEcoProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final errorColor = Theme.of(context).colorScheme.error;
    final greenColor = RenaultSportPalette.shiftGreen(context);
    final goldColor = RenaultSportPalette.accentGold(context);
    final insetBg = RenaultSportPalette.cardInsetBg(context);
    final insetBorder = RenaultSportPalette.cardInsetBorder(context);
    final subtle = RenaultSportPalette.subtleText(context);
    final scoreColor = _scoreColor(context, eco.overallScore, eco.hasSamples);
    final leaves = eco.hasSamples ? eco.ecoLeaves : 0;
    final shiftUrgent = eco.shiftAdvice == EcoShiftAdvice.shiftUp ||
        eco.shiftAdvice == EcoShiftAdvice.shiftDown;

    final liveRatioColor = eco.isDrivingNow
        ? _ratioColor(context, eco.instantaneousEcoRatio)
        : subtle;
    final liveChipLabel = !eco.isDrivingNow
        ? l10n.pick('PAUSA', 'PAUSE')
        : (eco.instantaneousEcoRatio >= 0.72
            ? 'ECO'
            : (eco.instantaneousEcoRatio >= 0.48
                ? 'MED'
                : l10n.pick('ALTO', 'HIGH')));

    return LayoutBuilder(
      builder: (context, constraints) {
        final s = (constraints.maxHeight / 400.0).clamp(0.85, 1.35);
        final isWide = constraints.maxWidth >= 520;
        final topBarHeight = (44 * s).clamp(40.0, 54.0);
        final footerHeight = (46 * s).clamp(42.0, 54.0);

        final topBar = Container(
          height: topBarHeight,
          padding: EdgeInsets.symmetric(horizontal: (12 * s).clamp(10.0, 16.0)),
          decoration: BoxDecoration(
            color: (eco.isDrivingNow && eco.instantaneousEcoRatio < 0.48)
                ? errorColor.withValues(alpha: 0.14)
                : insetBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (eco.isDrivingNow && eco.instantaneousEcoRatio < 0.48)
                  ? errorColor.withValues(alpha: 0.65)
                  : insetBorder,
            ),
          ),
          child: Row(
            children: [
              Icon(
                _tipIcon(eco),
                color: eco.isDrivingNow ? liveRatioColor : scoreColor,
                size: (20 * s).clamp(18.0, 26.0),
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
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: (14.5 * s).clamp(13.0, 19.0),
                      color: eco.isDrivingNow ? liveRatioColor : scoreColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.pick('AHORA', 'LIVE'),
                style: TextStyle(
                  fontSize: (10.5 * s).clamp(10.0, 13.0),
                  fontWeight: FontWeight.w700,
                  color: subtle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 42,
                child: Row(
                  children: List<Widget>.generate(10, (i) {
                    final segThreshold = (i + 1) / 10.0;
                    final lit = eco.hasSamples &&
                        segThreshold <= eco.instantaneousEcoRatio + 0.04;
                    final segColor =
                        i >= 7 ? greenColor : (i >= 4 ? goldColor : errorColor);
                    return Expanded(
                      child: Container(
                        height: (16 * s).clamp(13.0, 22.0),
                        margin: EdgeInsets.only(
                          right: i == 9 ? 0 : (isWide ? 3 : 2),
                        ),
                        decoration: BoxDecoration(
                          color: lit
                              ? segColor
                              : insetBorder.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: liveRatioColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: liveRatioColor.withValues(alpha: 0.6),
                  ),
                ),
                child: Text(
                  liveChipLabel,
                  style: AppTheme.telemetryNumericStyle(
                    fontSize: (10.5 * s).clamp(10.0, 13.0),
                    color: liveRatioColor,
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
            color: insetBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: eco.hasSamples
                  ? scoreColor.withValues(alpha: 0.5)
                  : insetBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'SCORE ECO',
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: (12 * s).clamp(11.0, 15.0),
                      color: subtle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        eco.localizedRatingLabel(l10n),
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: (12.5 * s).clamp(11.0, 15.5),
                          color: scoreColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      eco.activeSourceLabel,
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: (10 * s).clamp(9.5, 12.5),
                        color: primary,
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
                          style: AppTheme.digitalDisplayStyle(
                            fontSize: 72,
                            color: scoreColor,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '/100',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: subtle,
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
                                padding: const EdgeInsets.only(right: 4),
                                child: Icon(
                                  Icons.eco_rounded,
                                  size: (21 * s).clamp(17.0, 27.0),
                                  color: i < leaves
                                      ? scoreColor
                                      : subtle.withValues(alpha: 0.25),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$leaves/5',
                    style: AppTheme.telemetryNumericStyle(
                      fontSize: (13 * s).clamp(11.5, 16.5),
                      color: scoreColor,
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
        final gearCardColor = shiftUrgent
            ? goldColor
            : (eco.isCoastingNow ? greenColor : scoreColor);
        final gearActionCard = Container(
          padding: EdgeInsets.symmetric(
            horizontal: (10 * s).clamp(8.0, 14.0),
            vertical: (6 * s).clamp(5.0, 10.0),
          ),
          decoration: BoxDecoration(
            color: shiftUrgent
                ? goldColor.withValues(alpha: 0.16)
                : (eco.isCoastingNow
                    ? greenColor.withValues(alpha: 0.12)
                    : insetBg),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (shiftUrgent || eco.isCoastingNow)
                  ? gearCardColor
                  : insetBorder,
              width: (shiftUrgent || eco.isCoastingNow) ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: (64 * s).clamp(54.0, 82.0),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor.withValues(
                        alpha: 0.45,
                      ),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: insetBorder),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      l10n.pick('MARCHA', 'GEAR'),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: (9.5 * s).clamp(9.0, 11.5),
                        fontWeight: FontWeight.w700,
                        color: subtle,
                      ),
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          gearLabel,
                          style: AppTheme.digitalDisplayStyle(
                            fontSize: 26,
                            color: gearCardColor,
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
                              size: (20 * s).clamp(17.0, 26.0),
                              color: gearCardColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              eco.shiftAdvice.localizedShortLabel(l10n),
                              style: AppTheme.renaultSportHeaderStyle(
                                fontSize: (15 * s).clamp(13.0, 20.0),
                                color: gearCardColor,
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
                              ? '${eco.liveRpm.round()} RPM · ${eco.liveSpeedKmh.round()} km/h'
                              : '${eco.liveSpeedKmh.round()} km/h',
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: (11.5 * s).clamp(10.5, 14.0),
                            color: subtle,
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

        final summaryRow = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: (9 * s).clamp(7.0, 12.0),
                  vertical: (5 * s).clamp(4.0, 8.0),
                ),
                decoration: BoxDecoration(
                  color: insetBg,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: eco.isCoastingNow ? greenColor : insetBorder,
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
                        style: TextStyle(
                          fontSize: (10 * s).clamp(9.5, 12.0),
                          fontWeight: FontWeight.w700,
                          color: subtle,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${eco.coastingDistanceKm.toStringAsFixed(2)} km',
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: (18 * s).clamp(15.0, 24.0),
                            color: eco.isCoastingNow
                                ? greenColor
                                : Theme.of(context).colorScheme.onSurface,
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
                  horizontal: (9 * s).clamp(7.0, 12.0),
                  vertical: (5 * s).clamp(4.0, 8.0),
                ),
                decoration: BoxDecoration(
                  color: insetBg,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: insetBorder),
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
                        style: TextStyle(
                          fontSize: (10 * s).clamp(9.5, 12.0),
                          fontWeight: FontWeight.w700,
                          color: subtle,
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
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: (18 * s).clamp(15.0, 24.0),
                            color: scoreColor,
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
            Expanded(flex: 22, child: summaryRow),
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
          accelLiveTag = '$dvStr km/h·s';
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
              '${eco.liveSpeedKmh.round()} km/h · ${l10n.pick('FLUIDO', 'FLOW')}';
        }

        final pillarsCol = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ModernPillarTile(
                icon: Icons.speed_rounded,
                title: l10n.pick('Aceleración', 'Acceleration'),
                liveTag: accelLiveTag,
                score: eco.accelerationScore,
                instantScore: eco.instantAccelerationScore,
                available: eco.hasSamples,
                isDrivingNow: eco.isDrivingNow,
                color: _scoreColor(
                  context,
                  eco.accelerationScore,
                  eco.hasSamples,
                ),
                liveBadgeColor: eco.isHeavyThrottleNow ? errorColor : subtle,
                alertBadge: eco.isHeavyThrottleNow,
                insetBg: insetBg,
                insetBorder: insetBorder,
                subtle: subtle,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _ModernPillarTile(
                icon: Icons.swap_vert_rounded,
                title: l10n.pick('Cambios', 'Gear Shift'),
                liveTag: gearLiveTag,
                score: eco.gearShiftScore,
                instantScore: eco.instantGearShiftScore,
                available: eco.hasSamples,
                isDrivingNow: eco.isDrivingNow,
                color: _scoreColor(
                  context,
                  eco.gearShiftScore,
                  eco.hasSamples,
                ),
                liveBadgeColor: shiftUrgent ? goldColor : subtle,
                alertBadge: shiftUrgent,
                insetBg: insetBg,
                insetBorder: insetBorder,
                subtle: subtle,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _ModernPillarTile(
                icon: Icons.timeline_rounded,
                title: l10n.pick('Anticipación', 'Anticipation'),
                liveTag: anticLiveTag,
                score: eco.anticipationScore,
                instantScore: eco.instantAnticipationScore,
                available: eco.hasSamples,
                isDrivingNow: eco.isDrivingNow,
                color: _scoreColor(
                  context,
                  eco.anticipationScore,
                  eco.hasSamples,
                ),
                liveBadgeColor: eco.isHardBrakingNow
                    ? errorColor
                    : (eco.isCoastingNow ? greenColor : subtle),
                alertBadge: eco.isHardBrakingNow || eco.isCoastingNow,
                insetBg: insetBg,
                insetBorder: insetBorder,
                subtle: subtle,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: footerHeight,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: insetBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: insetBorder),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        eco.currentTip.localizedHint(l10n),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: (12 * s).clamp(11.0, 14.5),
                          color: subtle,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: double.infinity,
                    child: OutlinedButton(
                      onPressed: eco.hasSamples
                          ? () {
                              ref.read(tactileSoundProvider.notifier).playTap();
                              ref
                                  .read(drivingEcoProvider.notifier)
                                  .resetEcoSession();
                            }
                          : null,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: Text(
                        l10n.pick('REINICIAR', 'RESET'),
                        style: TextStyle(
                          fontSize: (12 * s).clamp(11.0, 14.5),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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
                        Expanded(flex: 60, child: pillarsCol),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 42, child: heroColumn),
                        const SizedBox(height: 8),
                        Expanded(flex: 58, child: pillarsCol),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ModernPillarTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String liveTag;
  final double score;
  final double instantScore;
  final bool available;
  final bool isDrivingNow;
  final Color color;
  final Color liveBadgeColor;
  final bool alertBadge;
  final Color insetBg;
  final Color insetBorder;
  final Color subtle;

  const _ModernPillarTile({
    required this.icon,
    required this.title,
    required this.liveTag,
    required this.score,
    required this.instantScore,
    required this.available,
    required this.isDrivingNow,
    required this.color,
    required this.liveBadgeColor,
    required this.alertBadge,
    required this.insetBg,
    required this.insetBorder,
    required this.subtle,
  });

  @override
  Widget build(BuildContext context) {
    final leaves = available ? DrivingEcoState.leavesForScore(score) : 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardH = constraints.maxHeight;
        final padV = (cardH * 0.09).clamp(4.0, 10.0);
        final padH = (cardH * 0.12).clamp(9.0, 14.0);
        final titleSize = (cardH * 0.19).clamp(12.5, 17.5);
        final chipSize = (cardH * 0.14).clamp(10.0, 13.5);
        final leafSize = (cardH * 0.17).clamp(12.0, 18.0);
        final scoreSize = (cardH * 0.28).clamp(16.0, 26.0);
        final barH = (cardH * 0.16).clamp(8.0, 14.0);

        return Container(
          padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
          decoration: BoxDecoration(
            color: insetBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: alertBadge
                  ? liveBadgeColor.withValues(alpha: 0.7)
                  : insetBorder,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: (cardH * 0.24).clamp(17.0, 26.0),
                      color: color,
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
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: titleSize,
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
                                  color: alertBadge
                                      ? liveBadgeColor.withValues(alpha: 0.18)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: alertBadge
                                        ? liveBadgeColor.withValues(alpha: 0.7)
                                        : insetBorder,
                                  ),
                                ),
                                child: Text(
                                  liveTag,
                                  style: AppTheme.telemetryNumericStyle(
                                    fontSize: chipSize,
                                    color: alertBadge ? liveBadgeColor : subtle,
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
                        children: [
                          for (var i = 0; i < 5; i++)
                            Padding(
                              padding: const EdgeInsets.only(right: 1.5),
                              child: Icon(
                                Icons.eco_rounded,
                                size: leafSize,
                                color: i < leaves
                                    ? color
                                    : subtle.withValues(alpha: 0.25),
                              ),
                            ),
                          const SizedBox(width: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                available ? '${score.round()}' : '--',
                                style: AppTheme.telemetryNumericStyle(
                                  fontSize: scoreSize,
                                  color: color,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '/100',
                                style: TextStyle(
                                  fontSize: (scoreSize * 0.5).clamp(10.0, 13.0),
                                  fontWeight: FontWeight.w600,
                                  color: subtle,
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
              SizedBox(height: (cardH * 0.06).clamp(3.0, 7.0)),
              SizedBox(
                height: barH,
                child: LayoutBuilder(
                  builder: (context, barBox) {
                    final avgFrac =
                        available ? (score / 100.0).clamp(0.0, 1.0) : 0.0;
                    final instFrac = (instantScore / 100.0).clamp(0.0, 1.0);
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(
                            value: avgFrac,
                            minHeight: barH,
                            backgroundColor:
                                insetBorder.withValues(alpha: 0.35),
                            valueColor: AlwaysStoppedAnimation<Color>(color),
                          ),
                        ),
                        if (available && isDrivingNow)
                          Positioned(
                            left: (barBox.maxWidth * instFrac - 1.5)
                                .clamp(0.0, barBox.maxWidth - 3.0),
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 3,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.onSurface,
                                borderRadius: BorderRadius.circular(1.5),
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
        );
      },
    );
  }
}
