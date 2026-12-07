import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../vehicle_garage/models/vehicle_garage_models.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import '../models/obd_telemetry_frame.dart';

/// Tacómetro Radial Sagem 0-8000 RPM (`CustomPainter` + `ShaderMask` + `Ticker` 60-120 FPS)
/// 100% responsivo (sin encimamientos ni desbordamientos en tablet ni teléfono).
class RenaultSportTachometerWidget extends ConsumerStatefulWidget {
  final ObdTelemetryFrame frame;
  final bool rpmOnlyMode;

  const RenaultSportTachometerWidget({
    super.key,
    required this.frame,
    this.rpmOnlyMode = true,
  });

  @override
  ConsumerState<RenaultSportTachometerWidget> createState() =>
      _RenaultSportTachometerWidgetState();
}

class _RenaultSportTachometerWidgetState
    extends ConsumerState<RenaultSportTachometerWidget>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final ValueNotifier<({double rpm, bool flashPhase})> _dialNotifier;
  double _displayRpm = 0.0;
  double _targetRpm = 0.0;
  Duration? _lastTickElapsed;
  bool _inLimiter = false;
  bool _isSimulator = false;

  @override
  void initState() {
    super.initState();
    _displayRpm = widget.frame.rpm;
    _targetRpm = widget.frame.rpm;
    _isSimulator = widget.frame.isSimulator;
    _dialNotifier = ValueNotifier<({double rpm, bool flashPhase})>(
      (rpm: _displayRpm, flashPhase: true),
    );
    _ticker = createTicker(_onTick);
    _syncTickerState();
  }

  @override
  void didUpdateWidget(covariant RenaultSportTachometerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _targetRpm = widget.frame.rpm;
    _isSimulator = widget.frame.isSimulator;
    final engineConfig = ref.read(vehicleGarageProvider).engineConfig;
    _inLimiter = widget.frame.shiftLightStageFor(engineConfig) ==
        ShiftLightStage.fuelCutLimiterFlash;
    _syncTickerState();
  }

  void _syncTickerState() {
    final needsTicker = (_targetRpm - _displayRpm).abs() >= 0.5 || _inLimiter;
    if (needsTicker && !_ticker.isActive) {
      _lastTickElapsed = null;
      _ticker.start();
    } else if (!needsTicker && _ticker.isActive) {
      _ticker.stop();
      _lastTickElapsed = null;
    }
  }

  void _onTick(Duration elapsed) {
    final dtSec = _lastTickElapsed == null
        ? (1.0 / 60.0)
        : ((elapsed - _lastTickElapsed!).inMicroseconds / 1000000.0)
            .clamp(0.001, 0.05);
    _lastTickElapsed = elapsed;

    final tau = _isSimulator
        ? 0.022
        : (_targetRpm >= _displayRpm ? 0.048 : 0.068);
    final alpha = 1.0 - math.exp(-dtSec / tau);
    final diff = _targetRpm - _displayRpm;
    if (diff.abs() < 0.5) {
      _displayRpm = _targetRpm;
    } else {
      _displayRpm += diff * alpha;
    }

    final flashPhase = (DateTime.now().millisecondsSinceEpoch ~/ 90).isEven;
    _dialNotifier.value = (rpm: _displayRpm, flashPhase: flashPhase);

    if ((_targetRpm - _displayRpm).abs() < 0.5 && !_inLimiter) {
      _ticker.stop();
      _lastTickElapsed = null;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _dialNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = ref.watch(clusterSkinProvider);
    final engineConfig = ref.watch(
      vehicleGarageProvider.select((s) => s.engineConfig),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nextInLimiter = widget.frame.shiftLightStageFor(engineConfig) ==
        ShiftLightStage.fuelCutLimiterFlash;
    if (nextInLimiter != _inLimiter) {
      _inLimiter = nextInLimiter;
      if (_inLimiter && !_ticker.isActive) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _syncTickerState();
        });
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = constraints.maxHeight;
        final showLedBar = availableHeight > 180;
        final dialAreaHeight =
            showLedBar ? math.max(120.0, availableHeight - 34.0) : availableHeight;
        final size = math.min(constraints.maxWidth, dialAreaHeight);

        final staticBezel = RepaintBoundary(
          child: ShaderMask(
            shaderCallback: (Rect bounds) {
              return LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? <Color>[
                        Colors.white,
                        skin.primaryDialColor.withValues(alpha: 0.92),
                        Colors.white,
                      ]
                    : <Color>[
                        RenaultSportPalette.mondialBlue,
                        Colors.black87,
                        RenaultSportPalette.cupNeedleRed,
                      ],
                stops: const <double>[0.0, 0.55, 1.0],
              ).createShader(bounds);
            },
            blendMode: BlendMode.srcATop,
            child: CustomPaint(
              size: Size(size, size),
              painter: _SagemBezelShaderRingPainter(isDark: isDark),
            ),
          ),
        );

        return ValueListenableBuilder<({double rpm, bool flashPhase})>(
          valueListenable: _dialNotifier,
          child: staticBezel,
          builder: (context, dial, bezelChild) {
            final smoothedFrame = widget.frame.copyWith(rpm: dial.rpm);
            final stage = smoothedFrame.shiftLightStageFor(engineConfig);
            final isCold = smoothedFrame.isEngineColdFor(engineConfig);
            final vvtActive = smoothedFrame.isVvtActiveFor(engineConfig);
            final gearText = smoothedFrame.estimatedGear == 0
                ? 'N'
                : '${smoothedFrame.estimatedGear}';

            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (showLedBar) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: _ProgressiveShiftLightBar(
                      rpm: dial.rpm,
                      isEngineCold: isCold,
                      stage: stage,
                      engineConfig: engineConfig,
                      flashPhase: dial.flashPhase,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Expanded(
                  child: Center(
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (bezelChild != null) bezelChild,
                          CustomPaint(
                            size: Size(size, size),
                            painter: _RenaultSportTachometerPainter(
                              rpm: dial.rpm,
                              coolantTempC: smoothedFrame.coolantTempC,
                              isEngineCold: isCold,
                              shiftStage: stage,
                              vvtActive: vvtActive,
                              engineConfig: engineConfig,
                              skin: skin,
                              isDark: isDark,
                              flashPhase: dial.flashPhase,
                            ),
                          ),

                          // Zona superior libre (arriba del eje, abajo del número 4)
                          Positioned(
                            top: size * 0.27,
                            width: size * 0.44,
                            height: size * 0.095,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: _EngineThermalStatusBadge(
                                isEngineCold: isCold,
                                vvtActive: vvtActive,
                                engineConfig: engineConfig,
                                isDark: isDark,
                              ),
                            ),
                          ),

                          if (widget.rpmOnlyMode)
                            // En modo solo-RPM: display digital amplio y limpio sin velocidad ni marcha
                            Positioned(
                              bottom: size * 0.11,
                              width: size * 0.46,
                              height: size * 0.25,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${smoothedFrame.rpm.round()}',
                                      style: AppTheme.digitalDisplayStyle(
                                        fontSize: 40,
                                        color: stage ==
                                                ShiftLightStage
                                                    .optimalGreenShift
                                            ? RenaultSportPalette.oemShiftGreen
                                            : stage ==
                                                        ShiftLightStage
                                                            .fuelCutLimiterFlash &&
                                                    dial.flashPhase
                                                ? RenaultSportPalette
                                                    .revLimiterRed
                                                : (isDark
                                                    ? Colors.white
                                                    : const Color(0xFF0F172A)),
                                      ),
                                    ),
                                    Text(
                                      'RPM',
                                      style: AppTheme.telemetryNumericStyle(
                                        fontSize: 13,
                                        color: skin.primaryDialColor,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else ...[
                            // Zona inferior media (entre eje y la base, despejada de dígitos 0 y 8)
                            Positioned(
                              bottom: size * 0.17,
                              width: size * 0.40,
                              height: size * 0.17,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: skin.primaryDialColor
                                            .withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: skin.primaryDialColor,
                                          width: 1.4,
                                        ),
                                      ),
                                      child: Text(
                                        gearText,
                                        style: AppTheme.digitalDisplayStyle(
                                          fontSize: 26,
                                          color: skin.primaryDialColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      '${smoothedFrame.speedKmh}',
                                      style: AppTheme.digitalDisplayStyle(
                                        fontSize: 34,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'KM/H',
                                      style: AppTheme.telemetryNumericStyle(
                                        fontSize: 11,
                                        color: isDark
                                            ? Colors.white54
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Zona inferior abierta del dial: RPM digitales
                            Positioned(
                              bottom: size * 0.06,
                              width: size * 0.50,
                              height: size * 0.095,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${smoothedFrame.rpm.round()} RPM',
                                  style: AppTheme.telemetryNumericStyle(
                                    fontSize: 16,
                                    color: stage ==
                                            ShiftLightStage.optimalGreenShift
                                        ? RenaultSportPalette.oemShiftGreen
                                        : stage ==
                                                    ShiftLightStage
                                                        .fuelCutLimiterFlash &&
                                                dial.flashPhase
                                            ? RenaultSportPalette.revLimiterRed
                                            : skin.primaryDialColor,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _EngineThermalStatusBadge extends StatelessWidget {
  final bool isEngineCold;
  final bool vvtActive;
  final VehicleEngineConfig engineConfig;
  final bool isDark;

  const _EngineThermalStatusBadge({
    required this.isEngineCold,
    required this.vvtActive,
    required this.engineConfig,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final coldLimitK = (engineConfig.coldRpmLimit / 1000)
        .toStringAsFixed(1)
        .replaceAll('.0', '');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isEngineCold
            ? RenaultSportPalette.coldEngineAmber.withValues(alpha: 0.18)
            : vvtActive
                ? RenaultSportPalette.oemShiftGreen.withValues(alpha: 0.20)
                : (isDark ? Colors.black26 : Colors.black12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isEngineCold
              ? RenaultSportPalette.coldEngineAmber
              : vvtActive
                  ? RenaultSportPalette.oemShiftGreen
                  : (isDark ? Colors.white24 : Colors.black26),
        ),
      ),
      child: Text(
        isEngineCold
            ? 'COLD <${engineConfig.coldTempThresholdC.round()}°C (${coldLimitK}K MAX)'
            : vvtActive
                ? 'VVT ON'
                : 'WARM MAP',
        style: AppTheme.telemetryNumericStyle(
          fontSize: 10,
          color: isEngineCold
              ? RenaultSportPalette.coldEngineAmber
              : vvtActive
                  ? RenaultSportPalette.oemShiftGreen
                  : (isDark ? Colors.white70 : Colors.black87),
        ),
      ),
    );
  }
}

class _ProgressiveShiftLightBar extends StatelessWidget {
  final double rpm;
  final bool isEngineCold;
  final ShiftLightStage stage;
  final VehicleEngineConfig engineConfig;
  final bool flashPhase;

  const _ProgressiveShiftLightBar({
    required this.rpm,
    required this.isEngineCold,
    required this.stage,
    required this.engineConfig,
    required this.flashPhase,
  });

  @override
  Widget build(BuildContext context) {
    const totalLeds = 15;
    final startRpm = isEngineCold
        ? math.max(1500.0, engineConfig.coldRpmLimit - 1400.0)
        : math.max(2500.0, engineConfig.shiftLightRpm - 1950.0);
    final maxRpm = isEngineCold
        ? engineConfig.coldRpmLimit + 200.0
        : engineConfig.redlineRpm;
    final span = math.max(200.0, maxRpm - startRpm);
    final progress = ((rpm - startRpm) / span).clamp(0.0, 1.0);
    final activeLeds = (progress * totalLeds).round();

    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0C0F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: stage == ShiftLightStage.fuelCutLimiterFlash && flashPhase
              ? RenaultSportPalette.revLimiterRed
              : const Color(0xFF282E38),
          width: 1.2,
        ),
      ),
      child: Row(
        children: List<Widget>.generate(totalLeds, (index) {
          final isLit = index < activeLeds;
          Color ledColor;
          if (stage == ShiftLightStage.fuelCutLimiterFlash) {
            ledColor = flashPhase
                ? RenaultSportPalette.revLimiterRed
                : const Color(0xFF00AAFF);
          } else if (index < 6) {
            ledColor = RenaultSportPalette.oemShiftGreen;
          } else if (index < 11) {
            ledColor = RenaultSportPalette.siriusLiquidYellow;
          } else {
            ledColor = RenaultSportPalette.revLimiterRed;
          }

          return Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.8),
              decoration: BoxDecoration(
                color: isLit ? ledColor : const Color(0xFF1E222A),
                borderRadius: BorderRadius.circular(2.5),
                boxShadow: isLit
                    ? <BoxShadow>[
                        BoxShadow(
                          color: ledColor.withValues(alpha: 0.75),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _SagemBezelShaderRingPainter extends CustomPainter {
  final bool isDark;
  const _SagemBezelShaderRingPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 3;
    final scale = (radius / 150.0).clamp(0.55, 1.35);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6 * scale
      ..color = Colors.white;
    canvas.drawCircle(center, radius, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _SagemBezelShaderRingPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _RenaultSportTachometerPainter extends CustomPainter {
  final double rpm;
  final double coolantTempC;
  final bool isEngineCold;
  final ShiftLightStage shiftStage;
  final bool vvtActive;
  final VehicleEngineConfig engineConfig;
  final ClusterSkinEdition skin;
  final bool isDark;
  final bool flashPhase;

  const _RenaultSportTachometerPainter({
    required this.rpm,
    required this.coolantTempC,
    required this.isEngineCold,
    required this.shiftStage,
    required this.vvtActive,
    required this.engineConfig,
    required this.skin,
    required this.isDark,
    required this.flashPhase,
  });

  static const double _startAngle = 135.0 * (math.pi / 180.0);
  static const double _sweepAngle = 270.0 * (math.pi / 180.0);
  static const double _maxScaleRpm = 8000.0;

  double _rpmToAngle(double value) {
    final clamped = value.clamp(0.0, _maxScaleRpm);
    return _startAngle + (_sweepAngle * (clamped / _maxScaleRpm));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 8;
    final scale = (radius / 150.0).clamp(0.55, 1.35);

    final dialBgPaint = Paint()
      ..shader = RadialGradient(
        colors: isDark
            ? <Color>[
                const Color(0xFF1A1E26),
                const Color(0xFF0D1015),
              ]
            : <Color>[
                const Color(0xFFFFFFFF),
                const Color(0xFFDCE3EA),
              ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, dialBgPaint);

    final arcRect = Rect.fromCircle(center: center, radius: radius * 0.87);

    final baseTrackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11.0 * scale
      ..strokeCap = StrokeCap.butt
      ..color = isDark ? const Color(0xFF252A34) : const Color(0xFFCBD5E1);
    canvas.drawArc(arcRect, _startAngle, _sweepAngle, false, baseTrackPaint);

    if (isEngineCold) {
      final coldWarnStart = _rpmToAngle(engineConfig.coldRpmLimit);
      final coldRedThreshold =
          math.min(engineConfig.coldRpmLimit + 1000.0, 8000.0);
      final coldWarnSweep = _rpmToAngle(coldRedThreshold) - coldWarnStart;
      canvas.drawArc(
        arcRect,
        coldWarnStart,
        coldWarnSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11.0 * scale
          ..color = RenaultSportPalette.coldEngineAmber,
      );

      final coldRedStart = _rpmToAngle(coldRedThreshold);
      final coldRedSweep = _rpmToAngle(8000.0) - coldRedStart;
      canvas.drawArc(
        arcRect,
        coldRedStart,
        coldRedSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11.0 * scale
          ..color = RenaultSportPalette.revLimiterRed,
      );
    } else {
      final vvtStart = _rpmToAngle(engineConfig.vvtActivationRpm);
      final vvtEnd = math.max(
        engineConfig.vvtActivationRpm,
        engineConfig.shiftLightRpm,
      );
      final vvtSweep = _rpmToAngle(vvtEnd) - vvtStart;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius * 0.79),
        vvtStart,
        vvtSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5 * scale
          ..color = skin.primaryDialColor.withValues(alpha: 0.45),
      );

      final greenShiftStart = _rpmToAngle(engineConfig.shiftLightRpm);
      final greenShiftSweep =
          _rpmToAngle(engineConfig.redlineRpm) - greenShiftStart;
      canvas.drawArc(
        arcRect,
        greenShiftStart,
        greenShiftSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11.0 * scale
          ..color = RenaultSportPalette.oemShiftGreen,
      );

      final warmRedStart = _rpmToAngle(engineConfig.redlineRpm);
      final warmRedSweep = _rpmToAngle(8000.0) - warmRedStart;
      canvas.drawArc(
        arcRect,
        warmRedStart,
        warmRedSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11.0 * scale
          ..color = RenaultSportPalette.revLimiterRed,
      );
    }

    final activeSweep = _rpmToAngle(rpm) - _startAngle;
    final activeArcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5 * scale
      ..strokeCap = StrokeCap.round
      ..color = shiftStage == ShiftLightStage.fuelCutLimiterFlash
          ? RenaultSportPalette.revLimiterRed
          : shiftStage == ShiftLightStage.optimalGreenShift
              ? RenaultSportPalette.oemShiftGreen
              : skin.primaryDialColor;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.91),
      _startAngle,
      activeSweep,
      false,
      activeArcPaint,
    );

    for (var i = 0; i <= 32; i++) {
      final tickRpm = i * 250.0;
      final angle = _rpmToAngle(tickRpm);
      final isMajor = i % 4 == 0;
      final isHalf = i % 2 == 0 && !isMajor;

      final outerR = radius * 0.85;
      final innerR =
          outerR - (isMajor ? 12.0 * scale : (isHalf ? 7.5 * scale : 4.2 * scale));

      final p1 = Offset(
        center.dx + outerR * math.cos(angle),
        center.dy + outerR * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + innerR * math.cos(angle),
        center.dy + innerR * math.sin(angle),
      );

      final isRedZoneTick =
          (isEngineCold && tickRpm >= engineConfig.coldRpmLimit) ||
              (!isEngineCold && tickRpm >= engineConfig.redlineRpm);

      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..strokeWidth = (isMajor ? 2.6 : 1.3) * scale
          ..color = isRedZoneTick
              ? RenaultSportPalette.revLimiterRed
              : (isDark ? const Color(0xFFF3F4F6) : const Color(0xFF0F172A)),
      );

      if (isMajor) {
        final numberVal = (tickRpm ~/ 1000).toString();
        final textRadius = radius * 0.70;
        final textOffset = Offset(
          center.dx + textRadius * math.cos(angle),
          center.dy + textRadius * math.sin(angle),
        );

        final tp = TextPainter(
          text: TextSpan(
            text: numberVal,
            style: AppTheme.telemetryNumericStyle(
              fontSize: radius * 0.105,
              color: isRedZoneTick
                  ? RenaultSportPalette.revLimiterRed
                  : (isDark ? skin.primaryDialColor : RenaultSportPalette.mondialBlue),
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        tp.paint(
          canvas,
          Offset(textOffset.dx - tp.width / 2, textOffset.dy - tp.height / 2),
        );
      }
    }

    _drawOemGearshiftLightIcon(
      canvas: canvas,
      center: Offset(center.dx + radius * 0.34, center.dy - radius * 0.04),
      scale: scale,
      stage: shiftStage,
      flashPhase: flashPhase,
    );

    final needleAngle = _rpmToAngle(rpm);
    final needleLength = radius * 0.78;
    final tailLength = radius * 0.16;

    final tip = Offset(
      center.dx + needleLength * math.cos(needleAngle),
      center.dy + needleLength * math.sin(needleAngle),
    );
    final tail = Offset(
      center.dx - tailLength * math.cos(needleAngle),
      center.dy - tailLength * math.sin(needleAngle),
    );

    canvas.drawLine(
      tail.translate(2, 4),
      tip.translate(2, 4),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..strokeWidth = 4.6 * scale
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    canvas.drawLine(
      tail,
      tip,
      Paint()
        ..color = shiftStage == ShiftLightStage.optimalGreenShift
            ? RenaultSportPalette.oemShiftGreen
            : skin.needleColor
        ..strokeWidth = 3.8 * scale
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawCircle(center, radius * 0.08, Paint()..color = const Color(0xFF262B35));
    canvas.drawCircle(center, radius * 0.038, Paint()..color = skin.primaryDialColor);
  }

  void _drawOemGearshiftLightIcon({
    required Canvas canvas,
    required Offset center,
    required double scale,
    required ShiftLightStage stage,
    required bool flashPhase,
  }) {
    Color iconColor;
    var glowing = false;

    switch (stage) {
      case ShiftLightStage.off:
        iconColor = const Color(0xFF2B313D);
      case ShiftLightStage.coldProtectionWarning:
        iconColor = RenaultSportPalette.coldEngineAmber;
        glowing = true;
      case ShiftLightStage.optimalGreenShift:
        iconColor = RenaultSportPalette.oemShiftGreen;
        glowing = true;
      case ShiftLightStage.fuelCutLimiterFlash:
        iconColor = flashPhase
            ? RenaultSportPalette.revLimiterRed
            : RenaultSportPalette.oemShiftGreen;
        glowing = true;
    }

    if (glowing) {
      canvas.drawCircle(
        center,
        16 * scale,
        Paint()
          ..color = iconColor.withValues(alpha: 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }

    final paint = Paint()
      ..color = iconColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * scale
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(
      Offset(center.dx, center.dy - 6.5 * scale),
      3.6 * scale,
      Paint()..color = iconColor,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - 2.8 * scale),
      Offset(center.dx - 2.8 * scale, center.dy + 7.2 * scale),
      paint,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + 8.2 * scale),
        width: 14 * scale,
        height: 6.4 * scale,
      ),
      0,
      math.pi,
      false,
      paint,
    );

    final arrowPath = Path()
      ..moveTo(center.dx + 7.2 * scale, center.dy + 2.8 * scale)
      ..lineTo(center.dx + 7.2 * scale, center.dy - 7.2 * scale)
      ..moveTo(center.dx + 4.5 * scale, center.dy - 4.5 * scale)
      ..lineTo(center.dx + 7.2 * scale, center.dy - 7.2 * scale)
      ..lineTo(center.dx + 9.9 * scale, center.dy - 4.5 * scale);
    canvas.drawPath(arrowPath, paint);
  }

  @override
  bool shouldRepaint(covariant _RenaultSportTachometerPainter oldDelegate) {
    return oldDelegate.rpm != rpm ||
        oldDelegate.coolantTempC != coolantTempC ||
        oldDelegate.isEngineCold != isEngineCold ||
        oldDelegate.shiftStage != shiftStage ||
        oldDelegate.vvtActive != vvtActive ||
        oldDelegate.engineConfig != engineConfig ||
        oldDelegate.skin != skin ||
        oldDelegate.isDark != isDark ||
        oldDelegate.flashPhase != flashPhase;
  }
}
