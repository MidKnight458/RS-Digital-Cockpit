import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/rs_driving_eco_provider.dart';
import '../services/tactile_sound_service.dart';

/// Panel estilo **RS Moderno** para **Renault Driving Eco²** dentro del clúster deslizable.
class DrivingEcoModernPanel extends ConsumerWidget {
  const DrivingEcoModernPanel({super.key});

  Color _scoreColor(BuildContext context, double score, bool available) {
    if (!available) return RenaultSportPalette.subtleText(context);
    if (score >= 75.0) return RenaultSportPalette.shiftGreen(context);
    if (score >= 45.0) return RenaultSportPalette.accentGold(context);
    return Theme.of(context).colorScheme.error;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final eco = ref.watch(drivingEcoProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final insetBg = RenaultSportPalette.cardInsetBg(context);
    final insetBorder = RenaultSportPalette.cardInsetBorder(context);
    final subtle = RenaultSportPalette.subtleText(context);
    final scoreColor = _scoreColor(context, eco.overallScore, eco.hasSamples);
    final leaves = eco.hasSamples ? eco.ecoLeaves : 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 470;

        final heroBox = Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: insetBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: eco.hasSamples
                  ? scoreColor.withValues(alpha: 0.45)
                  : insetBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.eco_rounded, color: scoreColor, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'DRIVING ECO²',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 13.5,
                        color: scoreColor,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      eco.activeSourceLabel,
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 10,
                        color: primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      flex: 58,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              eco.hasSamples
                                  ? '${eco.overallScore.round()}'
                                  : '--',
                              style: AppTheme.digitalDisplayStyle(
                                fontSize: 54,
                                color: scoreColor,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '/100',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: subtle,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 42,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: (eco.shiftAdvice == EcoShiftAdvice.shiftUp ||
                                  eco.shiftAdvice == EcoShiftAdvice.shiftDown)
                              ? RenaultSportPalette.accentGold(context)
                                  .withValues(alpha: 0.18)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (eco.shiftAdvice == EcoShiftAdvice.shiftUp ||
                                    eco.shiftAdvice == EcoShiftAdvice.shiftDown)
                                ? RenaultSportPalette.accentGold(context)
                                : insetBorder,
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'GSI · ${eco.liveGear > 0 ? 'M${eco.liveGear}' : '--'}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: subtle,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                eco.shiftAdvice.localizedShortLabel(l10n),
                                style: AppTheme.renaultSportHeaderStyle(
                                  fontSize: 12.5,
                                  color: (eco.shiftAdvice ==
                                              EcoShiftAdvice.shiftUp ||
                                          eco.shiftAdvice ==
                                              EcoShiftAdvice.shiftDown)
                                      ? RenaultSportPalette.accentGold(context)
                                      : scoreColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (var i = 0; i < 5; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Icon(
                        Icons.eco_rounded,
                        size: 16,
                        color: i < leaves
                            ? scoreColor
                            : subtle.withValues(alpha: 0.25),
                      ),
                    ),
                  const Spacer(),
                  Text(
                    '${eco.coastingDistanceKm.toStringAsFixed(2)} km ${l10n.pick('inercia', 'coast')}',
                    style: AppTheme.telemetryNumericStyle(
                      fontSize: 11,
                      color: subtle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        final pillarsCol = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ModernPillarTile(
                title: l10n.pick('Aceleración', 'Acceleration'),
                liveTag: 'TPS ${eco.liveThrottleTps.round()}%',
                score: eco.accelerationScore,
                available: eco.hasSamples,
                color: _scoreColor(
                  context,
                  eco.accelerationScore,
                  eco.hasSamples,
                ),
                insetBg: insetBg,
                insetBorder: insetBorder,
                subtle: subtle,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _ModernPillarTile(
                title: l10n.pick('Cambio de marcha', 'Gear Shift'),
                liveTag: '${eco.liveRpm.round()} RPM',
                score: eco.gearShiftScore,
                available: eco.hasSamples,
                color: _scoreColor(
                  context,
                  eco.gearShiftScore,
                  eco.hasSamples,
                ),
                insetBg: insetBg,
                insetBorder: insetBorder,
                subtle: subtle,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _ModernPillarTile(
                title: l10n.pick('Anticipación', 'Anticipation'),
                liveTag: '${eco.liveSpeedKmh.round()} km/h',
                score: eco.anticipationScore,
                available: eco.hasSamples,
                color: _scoreColor(
                  context,
                  eco.anticipationScore,
                  eco.hasSamples,
                ),
                insetBg: insetBg,
                insetBorder: insetBorder,
                subtle: subtle,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    eco.currentTip.localizedHint(l10n),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: subtle),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: eco.hasSamples
                      ? () {
                          ref.read(tactileSoundProvider.notifier).playTap();
                          ref
                              .read(drivingEcoProvider.notifier)
                              .resetEcoSession();
                        }
                      : null,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  child: Text(
                    l10n.pick('REINICIAR', 'RESET'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ],
        );

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 42, child: heroBox),
              const SizedBox(width: 10),
              Expanded(flex: 58, child: pillarsCol),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 42, child: heroBox),
            const SizedBox(height: 8),
            Expanded(flex: 58, child: pillarsCol),
          ],
        );
      },
    );
  }
}

class _ModernPillarTile extends StatelessWidget {
  final String title;
  final String liveTag;
  final double score;
  final bool available;
  final Color color;
  final Color insetBg;
  final Color insetBorder;
  final Color subtle;

  const _ModernPillarTile({
    required this.title,
    required this.liveTag,
    required this.score,
    required this.available,
    required this.color,
    required this.insetBg,
    required this.insetBorder,
    required this.subtle,
  });

  @override
  Widget build(BuildContext context) {
    final leaves = available ? DrivingEcoState.leavesForScore(score) : 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: insetBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: insetBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              for (var i = 0; i < 5; i++)
                Icon(
                  Icons.eco_rounded,
                  size: 12,
                  color: i < leaves ? color : subtle.withValues(alpha: 0.25),
                ),
              const SizedBox(width: 6),
              Text(
                liveTag,
                style: AppTheme.telemetryNumericStyle(
                  fontSize: 10.5,
                  color: subtle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                available ? '${score.round()}%' : '--',
                style: AppTheme.telemetryNumericStyle(
                  fontSize: 12.5,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: available ? (score / 100.0).clamp(0.0, 1.0) : 0.0,
              minHeight: 7,
              backgroundColor: insetBorder.withValues(alpha: 0.35),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }
}
