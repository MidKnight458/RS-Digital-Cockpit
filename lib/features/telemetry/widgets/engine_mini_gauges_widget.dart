import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import '../models/obd_telemetry_frame.dart';

/// Cuadrícula de mini-gauges radiales para los parámetros del motor F4R 736.
/// Al mostrarse esta vista en Cockpit, el bus K-Line dedica 0% a RPM y 100% a estos sensores.
class EngineMiniGaugesWidget extends ConsumerWidget {
  final ObdTelemetryFrame frame;

  const EngineMiniGaugesWidget({
    super.key,
    required this.frame,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final coldTemp = ref.watch(
      vehicleGarageProvider.select((s) => s.engineConfig.coldTempThresholdC),
    );
    final reduceGpuEffects = ref.watch(
      appSettingsProvider.select((s) => s.effectiveDisableHeavyEffects),
    );
    final isCold = frame.coolantTempC < coldTemp;
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final coolantColor = frame.coolantTempC >= 102.0
        ? RenaultSportPalette.revLimiterRed
        : (isCold ? RenaultSportPalette.coldEngineAmber : shiftGreen);

    final batteryColor = frame.batteryVolts > 0 && frame.batteryVolts < 11.8
        ? RenaultSportPalette.coldEngineAmber
        : RenaultSportPalette.accentCyan(context);

    final gauges = <Widget>[
      _MiniRadialGaugeCard(
        title: l10n.pick('TEMP MOTOR', 'COOLANT TEMP'),
        value: frame.coolantTempC,
        minValue: 0.0,
        maxValue: 120.0,
        displayValue: '${frame.coolantTempC.toStringAsFixed(0)}°C',
        subtitle: isCold
            ? l10n.pick(
                'FRÍO <${coldTemp.round()}°C',
                'COLD <${coldTemp.round()}°C',
              )
            : l10n.pick('ÓPTIMA', 'OPTIMAL'),
        accentColor: coolantColor,
        isDark: isDark,
        reduceGpuEffects: reduceGpuEffects,
      ),
      _MiniRadialGaugeCard(
        title: l10n.pick('ACELERADOR', 'THROTTLE'),
        value: frame.throttleTps,
        minValue: 0.0,
        maxValue: 100.0,
        displayValue: '${frame.throttleTps.toStringAsFixed(0)}%',
        subtitle: l10n.pick('MARIPOSA TPS', 'TPS BODY'),
        accentColor: primary,
        isDark: isDark,
        reduceGpuEffects: reduceGpuEffects,
      ),
      _MiniRadialGaugeCard(
        title: l10n.pick('BATERÍA', 'BATTERY'),
        value: frame.batteryVolts,
        minValue: 10.0,
        maxValue: 16.0,
        displayValue: '${frame.batteryVolts.toStringAsFixed(1)}V',
        subtitle: 'IAT ${frame.intakeAirTempC.toStringAsFixed(0)}°C',
        accentColor: batteryColor,
        isDark: isDark,
        reduceGpuEffects: reduceGpuEffects,
      ),
      _MiniRadialGaugeCard(
        title: l10n.pick('PRESIÓN MAP', 'MAP PRESSURE'),
        value: frame.intakeMapKpa.toDouble(),
        minValue: 10.0,
        maxValue: 110.0,
        displayValue: '${frame.intakeMapKpa} kPa',
        subtitle: l10n.pick('COLECTOR F4R', 'F4R MANIFOLD'),
        accentColor: RenaultSportPalette.accentGold(context),
        isDark: isDark,
        reduceGpuEffects: reduceGpuEffects,
      ),
      _MiniRadialGaugeCard(
        title: l10n.pick('AVANCE', 'TIMING'),
        value: frame.timingAdvance,
        minValue: -10.0,
        maxValue: 45.0,
        displayValue: '${frame.timingAdvance.toStringAsFixed(1)}°',
        subtitle: l10n.pick('ENCENDIDO', 'IGNITION'),
        accentColor: shiftGreen,
        isDark: isDark,
        reduceGpuEffects: reduceGpuEffects,
      ),
      _MiniRadialGaugeCard(
        title: l10n.pick('CARGA ECU', 'ECU LOAD'),
        value: frame.engineLoad,
        minValue: 0.0,
        maxValue: 100.0,
        displayValue: '${frame.engineLoad.toStringAsFixed(0)}%',
        subtitle: 'SIRIUS 34',
        accentColor: primary,
        isDark: isDark,
        reduceGpuEffects: reduceGpuEffects,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 520;
        final cols = isWide ? 3 : 2;
        final rows = isWide ? 2 : 3;

        // Si el contenedor tiene altura suficiente, repartir uniformemente sin scroll
        if (constraints.maxHeight >= (rows * 92.0)) {
          return Column(
            children: List<Widget>.generate(rows, (rowIndex) {
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: rowIndex < rows - 1 ? 8.0 : 0.0,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: List<Widget>.generate(cols, (colIndex) {
                      final idx = (rowIndex * cols) + colIndex;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: colIndex < cols - 1 ? 8.0 : 0.0,
                          ),
                          child: gauges[idx],
                        ),
                      );
                    }),
                  ),
                ),
              );
            }),
          );
        }

        // Respaldo seguro para alturas muy compactas
        return GridView.count(
          crossAxisCount: cols,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: isWide ? 1.25 : 1.15,
          children: gauges,
        );
      },
    );
  }
}

class _MiniRadialGaugeCard extends StatelessWidget {
  final String title;
  final double value;
  final double minValue;
  final double maxValue;
  final String displayValue;
  final String subtitle;
  final Color accentColor;
  final bool isDark;
  final bool reduceGpuEffects;

  const _MiniRadialGaugeCard({
    required this.title,
    required this.value,
    required this.minValue,
    required this.maxValue,
    required this.displayValue,
    required this.subtitle,
    required this.accentColor,
    required this.isDark,
    required this.reduceGpuEffects,
  });

  Widget _buildDialContent(double dialSize, double ratio) {
    return SizedBox(
      width: dialSize,
      height: dialSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size(dialSize, dialSize),
              painter: _MiniDialPainter(
                ratio: ratio,
                accentColor: accentColor,
                isDark: isDark,
              ),
            ),
          ),
          Positioned(
            bottom: dialSize * 0.06,
            width: dialSize * 0.72,
            height: dialSize * 0.28,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                displayValue,
                style: AppTheme.telemetryNumericStyle(
                  fontSize: 15,
                  color: accentColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final normalized = maxValue > minValue
        ? ((value - minValue) / (maxValue - minValue)).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101319) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.42),
          width: 1.1,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Expanded(
            child: LayoutBuilder(
              builder: (context, gaugeConstraints) {
                final dialSize = math.min(
                  gaugeConstraints.maxWidth,
                  gaugeConstraints.maxHeight,
                );
                return Center(
                  child: reduceGpuEffects
                      ? _buildDialContent(dialSize, normalized)
                      : TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: normalized),
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          builder: (context, animRatio, _) =>
                              _buildDialContent(dialSize, animRatio),
                        ),
                );
              },
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              subtitle,
              maxLines: 1,
              style: AppTheme.telemetryNumericStyle(
                fontSize: 9.5,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniDialPainter extends CustomPainter {
  final double ratio;
  final Color accentColor;
  final bool isDark;

  const _MiniDialPainter({
    required this.ratio,
    required this.accentColor,
    required this.isDark,
  });

  static const double _startAngle = 135.0 * (math.pi / 180.0);
  static const double _sweepAngle = 270.0 * (math.pi / 180.0);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.max(8.0, (math.min(size.width, size.height) / 2) - 4);
    final scale = (radius / 46.0).clamp(0.5, 1.8);

    // Fondo sutil del mini reloj
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = isDark ? const Color(0xFF161A22) : const Color(0xFFFFFFFF),
    );

    final arcRect = Rect.fromCircle(center: center, radius: radius * 0.80);

    // Pista base
    canvas.drawArc(
      arcRect,
      _startAngle,
      _sweepAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5 * scale
        ..strokeCap = StrokeCap.round
        ..color = isDark ? const Color(0xFF252B36) : const Color(0xFFCBD5E1),
    );

    // Arco activo
    if (ratio > 0.005) {
      canvas.drawArc(
        arcRect,
        _startAngle,
        _sweepAngle * ratio,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5 * scale
          ..strokeCap = StrokeCap.round
          ..color = accentColor,
      );
    }

    // Marcas de escala (9 ticks)
    for (var i = 0; i <= 8; i++) {
      final angle = _startAngle + (_sweepAngle * (i / 8.0));
      final outerR = radius * 0.92;
      final innerR = outerR - (i % 2 == 0 ? 4.5 * scale : 2.6 * scale);
      canvas.drawLine(
        Offset(
          center.dx + outerR * math.cos(angle),
          center.dy + outerR * math.sin(angle),
        ),
        Offset(
          center.dx + innerR * math.cos(angle),
          center.dy + innerR * math.sin(angle),
        ),
        Paint()
          ..strokeWidth = (i % 2 == 0 ? 1.5 : 1.0) * scale
          ..color = isDark ? Colors.white38 : Colors.black38,
      );
    }

    // Aguja del mini gauge
    final needleAngle = _startAngle + (_sweepAngle * ratio);
    final tip = Offset(
      center.dx + (radius * 0.66) * math.cos(needleAngle),
      center.dy + (radius * 0.66) * math.sin(needleAngle),
    );
    final tail = Offset(
      center.dx - (radius * 0.16) * math.cos(needleAngle),
      center.dy - (radius * 0.16) * math.sin(needleAngle),
    );

    canvas.drawLine(
      tail,
      tip,
      Paint()
        ..color = accentColor
        ..strokeWidth = 2.4 * scale
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawCircle(
      center,
      3.8 * scale,
      Paint()
        ..color = isDark ? const Color(0xFF262B35) : const Color(0xFF475569),
    );
    canvas.drawCircle(center, 1.8 * scale, Paint()..color = accentColor);
  }

  @override
  bool shouldRepaint(covariant _MiniDialPainter oldDelegate) {
    return oldDelegate.ratio != ratio ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isDark != isDark;
  }
}
