import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../sensors/g_force_sensor_service.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../providers/telemetry_providers.dart';

/// Medidor vectorial de Fuerzas G (`CustomPainter`).
class GForceBallWidget extends ConsumerWidget {
  final VoidCallback? onRequestChangeCard;

  const GForceBallWidget({
    super.key,
    this.onRequestChangeCard,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryAccent = Theme.of(context).colorScheme.primary;
    final gState = ref.watch(gForceSensorProvider);
    final reduceGpuEffects = ref.watch(
      appSettingsProvider.select((s) => s.effectiveDisableHeavyEffects),
    );
    final hwProfile = ref.watch(
      appSettingsProvider.select((s) => s.hardwareProfile),
    );
    final isSim = ref.watch(
      obdConnectionModeProvider
          .select((s) => s.mode == ObdConnectionMode.trackSimulator),
    );
    final missingImu =
        hwProfile.loaded && !hwProfile.hasAccelerometer && !isSim;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'G-FORCE MONITOR',
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 12.5,
                      color: primaryAccent,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () => ref
                          .read(gForceSensorProvider.notifier)
                          .calibrateZeroAtCurrentReading(),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: RenaultSportPalette.oemShiftGreen
                              .withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: RenaultSportPalette.oemShiftGreen
                                .withValues(alpha: 0.7),
                          ),
                        ),
                        child: Text(
                          l10n.pick('CALIBRAR', 'CALIBRATE'),
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: 9.5,
                            color: RenaultSportPalette.oemShiftGreen,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    InkWell(
                      onTap: () =>
                          ref.read(gForceSensorProvider.notifier).resetPeakG(),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: primaryAccent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${gState.peakG.toStringAsFixed(2)}G ↺',
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: 9.5,
                            color: primaryAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (missingImu)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: RenaultSportPalette.coldEngineAmber
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: RenaultSportPalette.coldEngineAmber
                        .withValues(alpha: 0.65),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.sensors_off_rounded,
                      size: 14,
                      color: RenaultSportPalette.coldEngineAmber,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l10n.pick(
                          'Sin sensor IMU en este equipo',
                          'No IMU sensor on this device',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: RenaultSportPalette.coldEngineAmber,
                        ),
                      ),
                    ),
                    if (onRequestChangeCard != null) ...[
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: onRequestChangeCard,
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: RenaultSportPalette.coldEngineAmber,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            l10n.pick('CAMBIAR', 'REPLACE'),
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _GForceVectorPainter(
                        gState: gState,
                        isDark: isDark,
                        accentColor: primaryAccent,
                        reduceGpuEffects: reduceGpuEffects,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _GReadoutChip(
                    label: 'LAT',
                    value:
                        '${gState.lateralG >= 0 ? '+' : ''}${gState.lateralG.toStringAsFixed(2)}G',
                    color: primaryAccent,
                  ),
                  const SizedBox(width: 16),
                  _GReadoutChip(
                    label: 'LON',
                    value:
                        '${gState.longitudinalG >= 0 ? '+' : ''}${gState.longitudinalG.toStringAsFixed(2)}G',
                    color: RenaultSportPalette.siriusLiquidYellow,
                  ),
                  const SizedBox(width: 16),
                  _GReadoutChip(
                    label: 'YAW',
                    value: '${gState.yawRateDegSec.toStringAsFixed(0)}°/s',
                    color: RenaultSportPalette.oemShiftGreen,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GReadoutChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _GReadoutChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600),
        ),
        Text(
          value,
          style: AppTheme.telemetryNumericStyle(
            fontSize: 12.5,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _GForceVectorPainter extends CustomPainter {
  final GForceTelemetryState gState;
  final bool isDark;
  final Color accentColor;
  final bool reduceGpuEffects;

  const _GForceVectorPainter({
    required this.gState,
    required this.isDark,
    required this.accentColor,
    required this.reduceGpuEffects,
  });

  static const double _maxScaleG = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius =
        math.max(10.0, (math.min(size.width, size.height) / 2) - 4);

    canvas.drawCircle(
      center,
      maxRadius,
      Paint()
        ..color = isDark ? const Color(0xFF101319) : const Color(0xFFF1F5F9),
    );

    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = isDark ? const Color(0xFF2B3240) : const Color(0xFFCBD5E1);

    for (final gRing in <double>[0.5, 1.0, 1.5]) {
      final r = maxRadius * (gRing / _maxScaleG);
      canvas.drawCircle(center, r, gridPaint);
    }

    canvas.drawLine(
      Offset(center.dx - maxRadius, center.dy),
      Offset(center.dx + maxRadius, center.dy),
      gridPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - maxRadius),
      Offset(center.dx, center.dy + maxRadius),
      gridPaint,
    );

    for (var i = 0; i < gState.trailPoints.length; i++) {
      final pt = gState.trailPoints[i];
      final alpha = (1.0 - (i / gState.trailPoints.length)) * 0.45;
      final offset = Offset(
        center.dx + (pt.x / _maxScaleG).clamp(-1.0, 1.0) * maxRadius,
        center.dy - (pt.y / _maxScaleG).clamp(-1.0, 1.0) * maxRadius,
      );
      canvas.drawCircle(
        offset,
        3.0,
        Paint()..color = accentColor.withValues(alpha: alpha),
      );
    }

    final ballOffset = Offset(
      center.dx + (gState.lateralG / _maxScaleG).clamp(-1.0, 1.0) * maxRadius,
      center.dy -
          (gState.longitudinalG / _maxScaleG).clamp(-1.0, 1.0) * maxRadius,
    );

    canvas.drawLine(
      center,
      ballOffset,
      Paint()
        ..color = accentColor.withValues(alpha: 0.7)
        ..strokeWidth = 2.0,
    );

    final haloPaint = Paint()
      ..color = accentColor.withValues(alpha: reduceGpuEffects ? 0.22 : 0.32);
    if (!reduceGpuEffects) {
      haloPaint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    }
    canvas.drawCircle(ballOffset, 10.0, haloPaint);
    canvas.drawCircle(ballOffset, 5.5, Paint()..color = accentColor);
    canvas.drawCircle(ballOffset, 2.2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _GForceVectorPainter oldDelegate) {
    return oldDelegate.gState != gState ||
        oldDelegate.isDark != isDark ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.reduceGpuEffects != reduceGpuEffects;
  }
}
