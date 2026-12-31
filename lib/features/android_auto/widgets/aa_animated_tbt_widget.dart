import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../models/open_headunit_models.dart';
import '../providers/open_headunit_provider.dart';

/// Flecha vectorial animada para navegación Turn-by-Turn de Android Auto.
/// Compatible con **RS Modern** (trazos redondeados) y **R.S. Monitor** (trazos rectos LCD).
class AaAnimatedManeuverArrow extends StatefulWidget {
  final int nextEventType;
  final int turnSide;
  final int turnNumber;
  final int turnAngle;
  final bool active;
  final bool urgent;
  final double size;
  final Color color;
  final Color? secondaryColor;
  final bool isRetro;
  final bool reduceGpuEffects;

  const AaAnimatedManeuverArrow({
    super.key,
    required this.nextEventType,
    required this.turnSide,
    this.turnNumber = -1,
    this.turnAngle = -1,
    required this.active,
    this.urgent = false,
    required this.size,
    required this.color,
    this.secondaryColor,
    this.isRetro = false,
    this.reduceGpuEffects = false,
  });

  @override
  State<AaAnimatedManeuverArrow> createState() =>
      _AaAnimatedManeuverArrowState();
}

class _AaAnimatedManeuverArrowState extends State<AaAnimatedManeuverArrow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _shouldAnimate {
    if (!widget.active) return !widget.reduceGpuEffects;
    return !widget.reduceGpuEffects || widget.urgent;
  }

  Duration get _cycleDuration =>
      Duration(milliseconds: widget.urgent ? 850 : 1450);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _cycleDuration,
    );
    if (_shouldAnimate) {
      _controller.repeat();
    } else {
      _controller.value = 0.5;
    }
  }

  @override
  void didUpdateWidget(covariant AaAnimatedManeuverArrow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.urgent != widget.urgent) {
      _controller.duration = _cycleDuration;
      if (_shouldAnimate) {
        _controller.repeat();
      }
    }
    if (_shouldAnimate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!_shouldAnimate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0.5;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maneuverKey = ValueKey<String>(
      '${widget.nextEventType}-${widget.turnSide}-${widget.turnNumber}-${widget.turnAngle}-${widget.active}',
    );
    final secondary =
        widget.secondaryColor ?? widget.color.withValues(alpha: 0.28);

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) {
          return FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.80, end: 1.0).animate(anim),
              child: child,
            ),
          );
        },
        child: RepaintBoundary(
          key: maneuverKey,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (_, __) {
              return CustomPaint(
                size: Size.square(widget.size),
                painter: _TurnByTurnArrowPainter(
                  nextEventType: widget.nextEventType,
                  turnSide: widget.turnSide,
                  turnNumber: widget.turnNumber,
                  turnAngle: widget.turnAngle,
                  active: widget.active,
                  urgent: widget.urgent,
                  phase: _controller.value,
                  color: widget.color,
                  secondaryColor: secondary,
                  isRetro: widget.isRetro,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TurnByTurnArrowPainter extends CustomPainter {
  final int nextEventType;
  final int turnSide;
  final int turnNumber;
  final int turnAngle;
  final bool active;
  final bool urgent;
  final double phase;
  final Color color;
  final Color secondaryColor;
  final bool isRetro;

  const _TurnByTurnArrowPainter({
    required this.nextEventType,
    required this.turnSide,
    required this.turnNumber,
    required this.turnAngle,
    required this.active,
    required this.urgent,
    required this.phase,
    required this.color,
    required this.secondaryColor,
    required this.isRetro,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = Offset(size.width / 2, size.height / 2);
    final cap = isRetro ? StrokeCap.square : StrokeCap.round;
    final join = isRetro ? StrokeJoin.miter : StrokeJoin.round;
    final strokeW = (s * 0.105).clamp(2.2, 16.0);
    final pulse = 0.5 + 0.5 * math.sin(phase * 2.0 * math.pi);

    final mainPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = cap
      ..strokeJoin = join;

    final mutedPaint = Paint()
      ..color = secondaryColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW * 0.78
      ..strokeCap = cap
      ..strokeJoin = join;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Anillo sutil pulsante cuando la maniobra está cerca (<= 150 m)
    if (active && urgent) {
      final ringRadius = s * (0.34 + 0.13 * phase);
      final ringPaint = Paint()
        ..color = color.withValues(alpha: (1.0 - phase) * 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, strokeW * 0.25);
      if (isRetro) {
        final half = ringRadius;
        canvas.drawRect(
          Rect.fromCenter(center: c, width: half * 2, height: half * 2),
          ringPaint,
        );
      } else {
        canvas.drawCircle(c, ringRadius, ringPaint);
      }
    }

    if (!active) {
      _drawStandbyRadar(canvas, s, c, pulse, mainPaint, mutedPaint, fillPaint);
      return;
    }

    final isLeft = turnSide == 1;
    final isRight = turnSide == 2;
    final dir = isLeft ? -1.0 : (isRight ? 1.0 : 1.0);

    switch (nextEventType) {
      case 14: // STRAIGHT
      case 1: // DEPART
        _drawStraightArrow(canvas, s, mainPaint, mutedPaint, fillPaint);
        break;
      case 3: // SLIGHT_TURN
        _drawSlightTurnArrow(
            canvas, s, isLeft ? -1.0 : 1.0, mainPaint, fillPaint);
        break;
      case 4: // TURN (90 deg)
        _drawRightAngleTurn(canvas, s, dir, mainPaint, mutedPaint, fillPaint);
        break;
      case 5: // SHARP_TURN
        _drawSharpTurnArrow(canvas, s, dir, mainPaint, fillPaint);
        break;
      case 6: // U_TURN
        _drawUTurnArrow(canvas, s, dir, mainPaint, fillPaint);
        break;
      case 7: // ON_RAMP
      case 8: // OFFRAMP
        _drawExitRampArrow(canvas, s, dir, mainPaint, mutedPaint, fillPaint);
        break;
      case 9: // FORK
        _drawForkArrow(canvas, s, dir, mainPaint, mutedPaint, fillPaint);
        break;
      case 10: // MERGE
        _drawMergeArrow(canvas, s, dir, mainPaint, mutedPaint, fillPaint);
        break;
      case 11: // ROUNDABOUT_ENTER
      case 12: // ROUNDABOUT_EXIT
      case 13: // ROUNDABOUT_ENTER_AND_EXIT
        _drawRoundaboutArrow(
            canvas, s, c, dir, mainPaint, mutedPaint, fillPaint);
        break;
      case 19: // DESTINATION
        _drawDestinationBeacon(
            canvas, s, c, pulse, mainPaint, mutedPaint, fillPaint);
        break;
      default:
        if (isLeft || isRight) {
          _drawRightAngleTurn(canvas, s, dir, mainPaint, mutedPaint, fillPaint);
        } else {
          _drawStraightArrow(canvas, s, mainPaint, mutedPaint, fillPaint);
        }
        break;
    }
  }

  void _drawArrowHead(
    Canvas canvas,
    Offset tip,
    double angleRad,
    double headLen,
    Paint fillPaint,
  ) {
    final back1 = tip -
        Offset(
          math.cos(angleRad - 0.58) * headLen,
          math.sin(angleRad - 0.58) * headLen,
        );
    final back2 = tip -
        Offset(
          math.cos(angleRad + 0.58) * headLen,
          math.sin(angleRad + 0.58) * headLen,
        );
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(back1.dx, back1.dy)
      ..lineTo(back2.dx, back2.dy)
      ..close();
    canvas.drawPath(path, fillPaint);
  }

  void _drawFlowChevron(
    Canvas canvas,
    Offset center,
    double angleRad,
    double halfSpan,
    double strokeW,
    double opacity,
  ) {
    final p = Paint()
      ..color = color.withValues(alpha: opacity.clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = isRetro ? StrokeCap.square : StrokeCap.round
      ..strokeJoin = isRetro ? StrokeJoin.miter : StrokeJoin.round;

    final left = center -
        Offset(
          math.cos(angleRad - 0.65) * halfSpan,
          math.sin(angleRad - 0.65) * halfSpan,
        );
    final right = center -
        Offset(
          math.cos(angleRad + 0.65) * halfSpan,
          math.sin(angleRad + 0.65) * halfSpan,
        );
    final path = Path()
      ..moveTo(left.dx, left.dy)
      ..lineTo(center.dx, center.dy)
      ..lineTo(right.dx, right.dy);
    canvas.drawPath(path, p);
  }

  void _drawStandbyRadar(
    Canvas canvas,
    double s,
    Offset c,
    double pulse,
    Paint mainPaint,
    Paint mutedPaint,
    Paint fillPaint,
  ) {
    final r = s * 0.36;
    if (isRetro) {
      canvas.drawRect(
        Rect.fromCenter(center: c, width: r * 2, height: r * 2),
        mutedPaint..strokeWidth = math.max(1.5, s * 0.04),
      );
    } else {
      canvas.drawCircle(
        c,
        r,
        mutedPaint..strokeWidth = math.max(1.5, s * 0.04),
      );
    }

    final sweepAngle = phase * 2.0 * math.pi - math.pi / 2;
    final sweepPaint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.8, s * 0.05)
      ..strokeCap = isRetro ? StrokeCap.square : StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      sweepAngle,
      0.85,
      false,
      sweepPaint,
    );

    final lift = (pulse - 0.5) * s * 0.04;
    final tip = Offset(c.dx, c.dy - s * 0.22 + lift);
    final left = Offset(c.dx - s * 0.14, c.dy + s * 0.15 + lift);
    final mid = Offset(c.dx, c.dy + s * 0.07 + lift);
    final right = Offset(c.dx + s * 0.14, c.dy + s * 0.15 + lift);
    final nav = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(mid.dx, mid.dy)
      ..lineTo(left.dx, left.dy)
      ..close();
    canvas.drawPath(nav, fillPaint);
  }

  void _drawStraightArrow(
    Canvas canvas,
    double s,
    Paint mainPaint,
    Paint mutedPaint,
    Paint fillPaint,
  ) {
    final cx = s * 0.5;
    final shift = (phase - 0.5) * s * 0.05;
    final stemBottom = Offset(cx, s * 0.84);
    final stemTop = Offset(cx, s * 0.28 + shift * 0.5);
    canvas.drawLine(stemBottom, stemTop, mainPaint);
    _drawArrowHead(
      canvas,
      Offset(cx, s * 0.13 + shift * 0.5),
      -math.pi / 2,
      s * 0.22,
      fillPaint,
    );

    // Chevron de flujo ascendente
    final flowY = s * (0.76 - 0.42 * phase);
    final flowAlpha = math.sin(phase * math.pi) * 0.85;
    _drawFlowChevron(
      canvas,
      Offset(cx, flowY),
      -math.pi / 2,
      s * 0.12,
      math.max(1.6, s * 0.04),
      flowAlpha,
    );
  }

  void _drawSlightTurnArrow(
    Canvas canvas,
    double s,
    double dir,
    Paint mainPaint,
    Paint fillPaint,
  ) {
    final hasCustomAngle = turnAngle >= 15 && turnAngle <= 165;
    final branchAngle = hasCustomAngle
        ? (-math.pi / 2 + dir * (turnAngle * math.pi / 180.0))
        : (-math.pi / 2 + dir * (math.pi / 4));
    final start = Offset(s * (0.5 - dir * 0.10), s * 0.84);
    final bend = Offset(s * (0.5 - dir * 0.10), s * 0.54);
    final end = bend +
        Offset(
          math.cos(branchAngle) * s * 0.36,
          math.sin(branchAngle) * s * 0.36,
        );
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..lineTo(bend.dx, bend.dy)
      ..lineTo(end.dx, end.dy);
    canvas.drawPath(path, mainPaint);

    final tip = end +
        Offset(
          math.cos(branchAngle) * s * 0.10,
          math.sin(branchAngle) * s * 0.10,
        );
    _drawArrowHead(canvas, tip, branchAngle, s * 0.21, fillPaint);

    final fp = Offset.lerp(bend, end, phase)!;
    _drawFlowChevron(
      canvas,
      fp,
      branchAngle,
      s * 0.10,
      math.max(1.5, s * 0.036),
      math.sin(phase * math.pi) * 0.75,
    );
  }

  void _drawRightAngleTurn(
    Canvas canvas,
    double s,
    double dir,
    Paint mainPaint,
    Paint mutedPaint,
    Paint fillPaint,
  ) {
    if (turnAngle >= 15 && turnAngle <= 165 && (turnAngle - 90).abs() >= 18) {
      _drawSlightTurnArrow(canvas, s, dir, mainPaint, fillPaint);
      return;
    }
    final stemX = s * (0.5 - dir * 0.16);
    final cornerY = s * 0.36;
    final tipX = s * (0.5 + dir * 0.29);
    final path = Path()
      ..moveTo(stemX, s * 0.84)
      ..lineTo(stemX, cornerY + s * 0.06);
    if (isRetro) {
      path
        ..lineTo(stemX, cornerY)
        ..lineTo(tipX - dir * s * 0.12, cornerY);
    } else {
      path
        ..quadraticBezierTo(stemX, cornerY, stemX + dir * s * 0.08, cornerY)
        ..lineTo(tipX - dir * s * 0.12, cornerY);
    }
    canvas.drawPath(path, mainPaint);

    final angle = dir > 0 ? 0.0 : math.pi;
    _drawArrowHead(canvas, Offset(tipX, cornerY), angle, s * 0.22, fillPaint);

    // Pulso de chevron avanzando hacia la salida
    final cx = stemX + (tipX - dir * s * 0.10 - stemX) * phase;
    _drawFlowChevron(
      canvas,
      Offset(cx, cornerY),
      angle,
      s * 0.095,
      math.max(1.4, s * 0.035),
      math.sin(phase * math.pi) * 0.75,
    );
  }

  void _drawSharpTurnArrow(
    Canvas canvas,
    double s,
    double dir,
    Paint mainPaint,
    Paint fillPaint,
  ) {
    final hasCustomAngle = turnAngle >= 95 && turnAngle <= 165;
    final angle = hasCustomAngle
        ? (-math.pi / 2 + dir * (turnAngle * math.pi / 180.0))
        : math.atan2(s * 0.32, dir * s * 0.42);
    final stemX = s * (0.5 - dir * 0.18);
    final apexY = s * 0.24;
    final end = Offset(stemX, apexY) +
        Offset(
          math.cos(angle) * s * 0.44,
          math.sin(angle) * s * 0.44,
        );
    final path = Path()
      ..moveTo(stemX, s * 0.82)
      ..lineTo(stemX, apexY)
      ..lineTo(end.dx, end.dy);
    canvas.drawPath(path, mainPaint);

    final tip =
        end + Offset(math.cos(angle) * s * 0.08, math.sin(angle) * s * 0.08);
    _drawArrowHead(canvas, tip, angle, s * 0.21, fillPaint);
  }

  void _drawUTurnArrow(
    Canvas canvas,
    double s,
    double dir,
    Paint mainPaint,
    Paint fillPaint,
  ) {
    final startX = s * (0.5 - dir * 0.18);
    final returnX = s * (0.5 + dir * 0.18);
    final archY = s * 0.34;
    final path = Path()
      ..moveTo(startX, s * 0.82)
      ..lineTo(startX, archY);
    if (isRetro) {
      path
        ..lineTo(startX, s * 0.19)
        ..lineTo(returnX, s * 0.19)
        ..lineTo(returnX, s * 0.59);
    } else {
      path
        ..cubicTo(
          startX,
          s * 0.12,
          returnX,
          s * 0.12,
          returnX,
          archY,
        )
        ..lineTo(returnX, s * 0.59);
    }
    canvas.drawPath(path, mainPaint);
    _drawArrowHead(
      canvas,
      Offset(returnX, s * 0.72),
      math.pi / 2,
      s * 0.21,
      fillPaint,
    );
  }

  void _drawExitRampArrow(
    Canvas canvas,
    double s,
    double dir,
    Paint mainPaint,
    Paint mutedPaint,
    Paint fillPaint,
  ) {
    final mainX = s * (0.5 - dir * 0.14);
    canvas.drawLine(
        Offset(mainX, s * 0.84), Offset(mainX, s * 0.18), mutedPaint);
    final exitStart = Offset(mainX, s * 0.78);
    final exitBend = Offset(mainX, s * 0.52);
    final exitEnd = Offset(s * (0.5 + dir * 0.24), s * 0.24);
    final path = Path()
      ..moveTo(exitStart.dx, exitStart.dy)
      ..lineTo(exitBend.dx, exitBend.dy)
      ..lineTo(exitEnd.dx, exitEnd.dy);
    canvas.drawPath(path, mainPaint);
    final angle =
        math.atan2(exitEnd.dy - exitBend.dy, exitEnd.dx - exitBend.dx);
    _drawArrowHead(
      canvas,
      exitEnd + Offset(math.cos(angle) * s * 0.08, math.sin(angle) * s * 0.08),
      angle,
      s * 0.20,
      fillPaint,
    );
  }

  void _drawForkArrow(
    Canvas canvas,
    double s,
    double dir,
    Paint mainPaint,
    Paint mutedPaint,
    Paint fillPaint,
  ) {
    final cx = s * 0.5;
    final split = Offset(cx, s * 0.54);
    // Rama secundaria tenue
    final other = Offset(cx - dir * s * 0.24, s * 0.26);
    canvas.drawPath(
      Path()
        ..moveTo(split.dx, split.dy)
        ..lineTo(other.dx, other.dy),
      mutedPaint,
    );
    // Rama principal resaltada
    final end = Offset(cx + dir * s * 0.24, s * 0.26);
    canvas.drawPath(
      Path()
        ..moveTo(cx, s * 0.84)
        ..lineTo(split.dx, split.dy)
        ..lineTo(end.dx, end.dy),
      mainPaint,
    );
    final angle = math.atan2(end.dy - split.dy, end.dx - split.dx);
    _drawArrowHead(
      canvas,
      end + Offset(math.cos(angle) * s * 0.08, math.sin(angle) * s * 0.08),
      angle,
      s * 0.20,
      fillPaint,
    );
  }

  void _drawMergeArrow(
    Canvas canvas,
    double s,
    double dir,
    Paint mainPaint,
    Paint mutedPaint,
    Paint fillPaint,
  ) {
    final cx = s * 0.5;
    canvas.drawPath(
      Path()
        ..moveTo(cx - dir * s * 0.24, s * 0.82)
        ..lineTo(cx, s * 0.50),
      mutedPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(cx + dir * s * 0.24, s * 0.82)
        ..lineTo(cx, s * 0.50)
        ..lineTo(cx, s * 0.26),
      mainPaint,
    );
    _drawArrowHead(
        canvas, Offset(cx, s * 0.14), -math.pi / 2, s * 0.21, fillPaint);
  }

  void _drawRoundaboutArrow(
    Canvas canvas,
    double s,
    Offset c,
    double dir,
    Paint mainPaint,
    Paint mutedPaint,
    Paint fillPaint,
  ) {
    final center = Offset(c.dx, s * 0.49);
    final radius = s * 0.19;
    // Entrada inferior
    canvas.drawLine(
      Offset(center.dx, s * 0.85),
      Offset(center.dx, center.dy + radius),
      mainPaint,
    );
    // Anillo glorieta
    canvas.drawCircle(center, radius, mutedPaint);
    const arcStart = math.pi / 2;
    if (turnAngle > 0 && turnAngle <= 360) {
      final exitAngleRad =
          -math.pi / 2 + (dir * turnAngle.clamp(25, 335) * math.pi / 180.0);
      var sweep = exitAngleRad - arcStart;
      if (dir > 0) {
        while (sweep > 0) {
          sweep -= 2 * math.pi;
        }
      } else {
        while (sweep < 0) {
          sweep += 2 * math.pi;
        }
      }
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        arcStart,
        sweep,
        false,
        mainPaint,
      );
      final exitStart = center +
          Offset(
            math.cos(exitAngleRad) * radius,
            math.sin(exitAngleRad) * radius,
          );
      final exitEnd = center +
          Offset(
            math.cos(exitAngleRad) * (radius + s * 0.17),
            math.sin(exitAngleRad) * (radius + s * 0.17),
          );
      canvas.drawLine(exitStart, exitEnd, mainPaint);
      _drawArrowHead(
        canvas,
        exitEnd +
            Offset(
              math.cos(exitAngleRad) * s * 0.07,
              math.sin(exitAngleRad) * s * 0.07,
            ),
        exitAngleRad,
        s * 0.18,
        fillPaint,
      );
    } else {
      final arcSweep = dir > 0 ? -math.pi : math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        arcStart,
        arcSweep,
        false,
        mainPaint,
      );
      // Salida lateral/superior según dirección
      final exitStart = Offset(center.dx + dir * radius, center.dy - s * 0.04);
      final exitEnd = Offset(center.dx + dir * s * 0.30, s * 0.24);
      canvas.drawLine(exitStart, exitEnd, mainPaint);
      final angle =
          math.atan2(exitEnd.dy - exitStart.dy, exitEnd.dx - exitStart.dx);
      _drawArrowHead(
        canvas,
        exitEnd +
            Offset(math.cos(angle) * s * 0.07, math.sin(angle) * s * 0.07),
        angle,
        s * 0.18,
        fillPaint,
      );
    }

    // Número de salida dentro de la glorieta
    if (turnNumber > 0) {
      final tp = TextPainter(
        text: TextSpan(
          text: '$turnNumber',
          style: isRetro
              ? AppTheme.rsMatrixStyle(
                  fontSize: (s * 0.22).clamp(10.0, 28.0),
                  color: color,
                )
              : TextStyle(
                  fontSize: (s * 0.20).clamp(10.0, 26.0),
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _drawDestinationBeacon(
    Canvas canvas,
    double s,
    Offset c,
    double pulse,
    Paint mainPaint,
    Paint mutedPaint,
    Paint fillPaint,
  ) {
    final pinCenter = Offset(c.dx, s * 0.40);
    final r = s * (0.20 + pulse * 0.05);
    canvas.drawCircle(
      Offset(c.dx, s * 0.78),
      s * (0.12 + pulse * 0.06),
      mutedPaint..strokeWidth = math.max(1.8, s * 0.04),
    );
    canvas.drawCircle(pinCenter, r * 0.85, mainPaint);
    canvas.drawCircle(pinCenter, s * 0.07, fillPaint);
    canvas.drawLine(
      Offset(c.dx, pinCenter.dy + r * 0.85),
      Offset(c.dx, s * 0.78),
      mainPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TurnByTurnArrowPainter oldDelegate) {
    return oldDelegate.nextEventType != nextEventType ||
        oldDelegate.turnSide != turnSide ||
        oldDelegate.turnNumber != turnNumber ||
        oldDelegate.turnAngle != turnAngle ||
        oldDelegate.active != active ||
        oldDelegate.urgent != urgent ||
        oldDelegate.phase != phase ||
        oldDelegate.color != color ||
        oldDelegate.secondaryColor != secondaryColor ||
        oldDelegate.isRetro != isRetro;
  }
}

/// Vista principal y tarjeta compacta de navegación **Turn-by-Turn** animada
/// alimentada por `NAVIGATION_UPDATE` de Open Headunit.
class AaAnimatedTurnByTurnView extends ConsumerStatefulWidget {
  final bool compact;
  final bool showOpenHeadunitButton;
  final VoidCallback? onQuickSwapCard;

  const AaAnimatedTurnByTurnView({
    super.key,
    this.compact = false,
    this.showOpenHeadunitButton = true,
    this.onQuickSwapCard,
  });

  @override
  ConsumerState<AaAnimatedTurnByTurnView> createState() =>
      _AaAnimatedTurnByTurnViewState();
}

class _AaAnimatedTurnByTurnViewState
    extends ConsumerState<AaAnimatedTurnByTurnView> {
  String _lastManeuverKey = '';
  int _maneuverPeakMeters = 0;

  double _computeApproachProgress(OpenHeadunitNavGuidance nav) {
    final key =
        '${nav.nextEventType}|${nav.turnSide}|${nav.road}|${nav.actionText}';
    final dist = nav.distanceMeters;
    if (key != _lastManeuverKey) {
      _lastManeuverKey = key;
      _maneuverPeakMeters = dist > 0 ? dist : 0;
    } else if (dist > _maneuverPeakMeters) {
      _maneuverPeakMeters = dist;
    }

    if (dist < 0) return 0.0;
    if (_maneuverPeakMeters <= 0) return 1.0;
    return (1.0 - (dist / _maneuverPeakMeters)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context);
    final theme = Theme.of(context);
    final primary = retro?.accent ?? theme.colorScheme.primary;
    final inkColor = retro?.ink ?? theme.colorScheme.onSurface;
    final mutedColor = retro?.muted ?? RenaultSportPalette.subtleText(context);
    final reduceGpuEffects = ref.watch(
      appSettingsProvider.select((s) => s.effectiveDisableHeavyEffects),
    );
    final ohu = ref.watch(openHeadunitProvider);
    final notifier = ref.read(openHeadunitProvider.notifier);
    final nav = ohu.navigation;
    final session = ohu.session;
    final hasGuidance = nav.hasActiveGuidance;
    final isUrgent =
        hasGuidance && nav.distanceMeters >= 0 && nav.distanceMeters <= 150;
    final accentColor = isUrgent
        ? (retro?.accent ?? RenaultSportPalette.revLimiterRed)
        : (retro?.ink ?? primary);
    final progress = hasGuidance ? _computeApproachProgress(nav) : 0.0;

    if (widget.compact) {
      return _buildCompactCardBody(
        context,
        l10n: l10n,
        retro: retro,
        primary: primary,
        accentColor: accentColor,
        inkColor: inkColor,
        mutedColor: mutedColor,
        reduceGpuEffects: reduceGpuEffects,
        ohu: ohu,
        notifier: notifier,
        nav: nav,
        hasGuidance: hasGuidance,
        isUrgent: isUrgent,
        progress: progress,
      );
    }

    return _buildExpandedScreenBody(
      context,
      l10n: l10n,
      retro: retro,
      theme: theme,
      primary: primary,
      accentColor: accentColor,
      inkColor: inkColor,
      mutedColor: mutedColor,
      reduceGpuEffects: reduceGpuEffects,
      ohu: ohu,
      notifier: notifier,
      session: session,
      nav: nav,
      hasGuidance: hasGuidance,
      isUrgent: isUrgent,
      progress: progress,
    );
  }

  Widget _buildCompactCardBody(
    BuildContext context, {
    required AppL10n l10n,
    required RsRetroPalette? retro,
    required Color primary,
    required Color accentColor,
    required Color inkColor,
    required Color mutedColor,
    required bool reduceGpuEffects,
    required OpenHeadunitState ohu,
    required OpenHeadunitNotifier notifier,
    required OpenHeadunitNavGuidance nav,
    required bool hasGuidance,
    required bool isUrgent,
    required double progress,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        final arrowSize = (maxH * 0.40).clamp(36.0, 96.0);
        final distFont = (maxH * 0.16).clamp(16.0, 30.0);

        final body = !hasGuidance
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AaAnimatedManeuverArrow(
                    nextEventType: 0,
                    turnSide: 3,
                    active: false,
                    size: arrowSize,
                    color: retro?.ink ?? primary,
                    secondaryColor:
                        retro?.line ?? primary.withValues(alpha: 0.25),
                    isRetro: retro != null,
                    reduceGpuEffects: reduceGpuEffects,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ohu.isInstalled
                        ? l10n.pick('ESPERANDO RUTA', 'AWAITING ROUTE')
                        : l10n.pick('SIN OPEN HEADUNIT', 'NO OPEN HEADUNIT'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: retro != null
                        ? AppTheme.rsMatrixStyle(
                            fontSize: 12,
                            color: retro.ink,
                          )
                        : TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: inkColor,
                          ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ohu.isInstalled
                        ? l10n.pick(
                            'Inicia ruta en Android Auto',
                            'Start route in Android Auto',
                          )
                        : l10n.pick(
                            'Instala Open Headunit',
                            'Install Open Headunit',
                          ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: retro != null
                        ? AppTheme.rsMatrixStyle(
                            fontSize: 9.5,
                            color: mutedColor,
                          )
                        : TextStyle(fontSize: 10.5, color: mutedColor),
                  ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AaAnimatedManeuverArrow(
                              nextEventType: nav.nextEventType,
                              turnSide: nav.turnSide,
                              turnNumber: nav.turnNumber,
                              turnAngle: nav.turnAngle,
                              active: true,
                              urgent: isUrgent,
                              size: arrowSize,
                              color: accentColor,
                              secondaryColor: retro?.line ??
                                  accentColor.withValues(alpha: 0.28),
                              isRetro: retro != null,
                              reduceGpuEffects: reduceGpuEffects,
                            ),
                            if (nav.distanceMeters >= 0 ||
                                nav.formattedNextTime.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  if (nav.distanceMeters >= 0)
                                    _AnimatedDistanceText(
                                      meters: nav.distanceMeters,
                                      fontSize: distFont,
                                      color: accentColor,
                                      isRetro: retro != null,
                                    ),
                                  if (nav.formattedNextTime.isNotEmpty) ...[
                                    if (nav.distanceMeters >= 0)
                                      Text(
                                        ' · ',
                                        style: retro != null
                                            ? AppTheme.rsMatrixStyle(
                                                fontSize: distFont * 0.6,
                                                color: mutedColor,
                                              )
                                            : TextStyle(
                                                fontSize: distFont * 0.6,
                                                color: mutedColor,
                                              ),
                                      ),
                                    Text(
                                      retro != null
                                          ? nav.formattedNextTime.toUpperCase()
                                          : nav.formattedNextTime,
                                      style: retro != null
                                          ? AppTheme.rsMatrixStyle(
                                              fontSize: (distFont * 0.56)
                                                  .clamp(10, 18),
                                              color: mutedColor,
                                            )
                                          : AppTheme.telemetryNumericStyle(
                                              fontSize: (distFont * 0.58)
                                                  .clamp(11, 18),
                                              color: mutedColor,
                                            ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _ApproachProgressBar(
                    progress: progress,
                    color: accentColor,
                    retro: retro,
                    height: 6,
                  ),
                  const SizedBox(height: 5),
                  _AnimatedLabelSwitcher(
                    text: nav.road.isNotEmpty
                        ? nav.road
                        : (nav.actionText.isNotEmpty
                            ? nav.actionText
                            : nav.destination),
                    style: retro != null
                        ? AppTheme.rsMatrixStyle(
                            fontSize: 12,
                            color: inkColor,
                          )
                        : TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: inkColor,
                          ),
                    upperCase: retro != null,
                  ),
                  if (nav.formattedRemainingTime.isNotEmpty ||
                      nav.formattedTotalDistance.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      <String>[
                        if (nav.formattedRemainingTime.isNotEmpty)
                          nav.formattedRemainingTime,
                        if (nav.formattedTotalDistance.isNotEmpty)
                          nav.formattedTotalDistance,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 10,
                              color: mutedColor,
                            )
                          : AppTheme.telemetryNumericStyle(
                              fontSize: 10.5,
                              color: mutedColor,
                            ),
                    ),
                  ],
                ],
              );

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: ohu.isInstalled
                ? () {
                    TactileSoundHook.playTap();
                    notifier.raiseProjection();
                  }
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: body,
            ),
          ),
        );
      },
    );
  }

  Widget _buildExpandedScreenBody(
    BuildContext context, {
    required AppL10n l10n,
    required RsRetroPalette? retro,
    required ThemeData theme,
    required Color primary,
    required Color accentColor,
    required Color inkColor,
    required Color mutedColor,
    required bool reduceGpuEffects,
    required OpenHeadunitState ohu,
    required OpenHeadunitNotifier notifier,
    required OpenHeadunitSessionState session,
    required OpenHeadunitNavGuidance nav,
    required bool hasGuidance,
    required bool isUrgent,
    required double progress,
  }) {
    final String statusText;
    final Color statusColor;
    if (!ohu.isInstalled) {
      statusText = l10n.pick('NO INSTALADO', 'NOT INSTALLED');
      statusColor = retro?.muted ?? Colors.orangeAccent;
    } else {
      statusText = session.phase.localizedLabel(l10n);
      statusColor = switch (session.phase) {
        OpenHeadunitSessionPhase.projecting ||
        OpenHeadunitSessionPhase.connected =>
          retro?.ink ?? RenaultSportPalette.shiftGreen(context),
        OpenHeadunitSessionPhase.connecting =>
          retro?.accent ?? RenaultSportPalette.accentGold(context),
        OpenHeadunitSessionPhase.failed =>
          retro?.accent ?? RenaultSportPalette.revLimiterRed,
        OpenHeadunitSessionPhase.disconnected => mutedColor,
      };
    }

    final headerBar = Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: (ohu.isInstalled && session.isActive)
                ? (retro != null
                    ? retro.inverseBg
                    : statusColor.withValues(alpha: 0.2))
                : (retro != null
                    ? retro.bg
                    : statusColor.withValues(alpha: 0.12)),
            borderRadius:
                retro != null ? BorderRadius.zero : BorderRadius.circular(14),
            border: Border.all(
              color: retro != null
                  ? retro.ink
                  : statusColor.withValues(alpha: 0.55),
              width: retro != null ? 1.4 : 1.0,
            ),
          ),
          child: Text(
            statusText,
            style: retro != null
                ? AppTheme.rsMatrixStyle(
                    fontSize: 10.5,
                    color: (ohu.isInstalled && session.isActive)
                        ? retro.inverseFg
                        : statusColor,
                  )
                : AppTheme.telemetryNumericStyle(
                    fontSize: 11,
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                  ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'TURN-BY-TURN',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: retro != null
                ? AppTheme.rsMatrixStyle(fontSize: 13.5, color: retro.ink)
                : AppTheme.renaultSportHeaderStyle(
                    fontSize: 14,
                    color: primary,
                  ),
          ),
        ),
        if (widget.showOpenHeadunitButton && ohu.isInstalled) ...[
          IconButton(
            key: const ValueKey<String>('ohu_voice_assist_button'),
            tooltip: l10n.pick(
              'Asistente de voz (Google / Gemini)',
              'Voice assistant (Google / Gemini)',
            ),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            padding: EdgeInsets.zero,
            onPressed: () {
              TactileSoundHook.playTap();
              notifier.triggerVoiceAssistant();
            },
            icon: Icon(
              Icons.mic_rounded,
              size: 19,
              color: retro?.ink ?? primary,
            ),
          ),
          if (session.isActive) ...[
            IconButton(
              key: const ValueKey<String>('ohu_call_answer_button'),
              tooltip: l10n.pick('Contestar llamada', 'Answer call'),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              padding: EdgeInsets.zero,
              onPressed: () {
                TactileSoundHook.playTap();
                notifier.answerCall();
              },
              icon: Icon(
                Icons.call_rounded,
                size: 18,
                color: retro?.ink ?? RenaultSportPalette.shiftGreen(context),
              ),
            ),
            IconButton(
              key: const ValueKey<String>('ohu_call_end_button'),
              tooltip: l10n.pick('Colgar llamada', 'End call'),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              padding: EdgeInsets.zero,
              onPressed: () {
                TactileSoundHook.playTap();
                notifier.endCall();
              },
              icon: Icon(
                Icons.call_end_rounded,
                size: 18,
                color: retro?.accent ?? RenaultSportPalette.revLimiterRed,
              ),
            ),
          ],
          const SizedBox(width: 4),
        ],
        if (widget.showOpenHeadunitButton)
          !ohu.isInstalled
              ? _CompactTbtButton(
                  key: const ValueKey<String>('ohu_download_button'),
                  icon: Icons.download_rounded,
                  label: l10n.pick(
                    'DESCARGAR OPEN HEADUNIT',
                    'DOWNLOAD OPEN HEADUNIT',
                  ),
                  retro: retro,
                  primary: primary,
                  onPressed: () {
                    TactileSoundHook.playTap();
                    notifier.openDownloadPage();
                  },
                )
              : _CompactTbtButton(
                  key: const ValueKey<String>('ohu_raise_or_open_button'),
                  icon: session.isActive
                      ? Icons.open_in_full_rounded
                      : Icons.launch_rounded,
                  label: session.isActive
                      ? l10n.pick('PROYECCIÓN', 'PROJECTION')
                      : l10n.pick('OPEN HEADUNIT', 'OPEN HEADUNIT'),
                  retro: retro,
                  primary: primary,
                  onPressed: () {
                    TactileSoundHook.playTap();
                    notifier.raiseProjection();
                  },
                ),
      ],
    );

    final cardChild = LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 560;
        final arrowSize = isWide
            ? (constraints.maxHeight * 0.56).clamp(90.0, 210.0)
            : (constraints.maxHeight * 0.34).clamp(76.0, 150.0);
        final distFont = isWide
            ? (constraints.maxHeight * 0.19).clamp(32.0, 66.0)
            : (constraints.maxHeight * 0.13).clamp(28.0, 50.0);

        final arrowPanel = Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AaAnimatedManeuverArrow(
              nextEventType: hasGuidance ? nav.nextEventType : 0,
              turnSide: hasGuidance ? nav.turnSide : 3,
              turnNumber: hasGuidance ? nav.turnNumber : -1,
              turnAngle: hasGuidance ? nav.turnAngle : -1,
              active: hasGuidance,
              urgent: isUrgent,
              size: arrowSize,
              color: hasGuidance ? accentColor : (retro?.ink ?? primary),
              secondaryColor:
                  retro?.line ?? accentColor.withValues(alpha: 0.28),
              isRetro: retro != null,
              reduceGpuEffects: reduceGpuEffects,
            ),
            if (hasGuidance) ...[
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: arrowSize * 1.25),
                child: _ApproachProgressBar(
                  progress: progress,
                  color: accentColor,
                  retro: retro,
                  height: retro != null ? 10 : 8,
                ),
              ),
            ],
          ],
        );

        final infoPanel = !hasGuidance
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: isWide
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  Text(
                    ohu.isInstalled
                        ? l10n.pick(
                            'ESPERANDO INDICACIONES',
                            'AWAITING DIRECTIONS',
                          )
                        : l10n.pick(
                            'INSTALA OPEN HEADUNIT',
                            'INSTALL OPEN HEADUNIT',
                          ),
                    textAlign: isWide ? TextAlign.left : TextAlign.center,
                    style: retro != null
                        ? AppTheme.rsMatrixStyle(
                            fontSize: 19,
                            color: retro.ink,
                          )
                        : AppTheme.renaultSportHeaderStyle(
                            fontSize: 20,
                            color: inkColor,
                          ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ohu.isInstalled
                        ? l10n.pick(
                            'Inicia una ruta en Android Auto y activa Compartir navegación con apps en Open Headunit.',
                            'Start a route in Android Auto and enable Share navigation with apps in Open Headunit.',
                          )
                        : l10n.pick(
                            'Conecta Open Headunit para recibir flechas animadas, metros y próxima calle en vivo.',
                            'Connect Open Headunit to receive live animated arrows, distance and next street.',
                          ),
                    textAlign: isWide ? TextAlign.left : TextAlign.center,
                    style: retro != null
                        ? AppTheme.rsMatrixStyle(
                            fontSize: 11.5,
                            color: mutedColor,
                          )
                        : TextStyle(fontSize: 13, color: mutedColor),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: isWide
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  if (nav.distanceMeters >= 0 ||
                      nav.formattedNextTime.isNotEmpty)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          if (nav.distanceMeters >= 0)
                            _AnimatedDistanceText(
                              meters: nav.distanceMeters,
                              fontSize: distFont,
                              color: accentColor,
                              isRetro: retro != null,
                            ),
                          if (nav.formattedNextTime.isNotEmpty) ...[
                            if (nav.distanceMeters >= 0)
                              const SizedBox(width: 10),
                            Text(
                              retro != null
                                  ? nav.formattedNextTime.toUpperCase()
                                  : nav.formattedNextTime,
                              style: retro != null
                                  ? AppTheme.rsMatrixStyle(
                                      fontSize: (distFont * 0.44).clamp(13, 24),
                                      color: mutedColor,
                                    )
                                  : AppTheme.telemetryNumericStyle(
                                      fontSize: (distFont * 0.46).clamp(14, 26),
                                      color: mutedColor,
                                    ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (nav.currentRoad.isNotEmpty &&
                      nav.currentRoad != nav.road) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${l10n.pick('EN', 'ON')}: ${retro != null ? nav.currentRoad.toUpperCase() : nav.currentRoad}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: isWide ? TextAlign.left : TextAlign.center,
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 10.5,
                              color: mutedColor,
                            )
                          : TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: mutedColor,
                            ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  _AnimatedLabelSwitcher(
                    text: nav.road.isNotEmpty
                        ? nav.road
                        : (nav.actionText.isNotEmpty
                            ? nav.actionText
                            : nav.destination),
                    textAlign: isWide ? TextAlign.left : TextAlign.center,
                    maxLines: 2,
                    style: retro != null
                        ? AppTheme.rsMatrixStyle(
                            fontSize: isWide ? 22 : 18,
                            color: inkColor,
                          )
                        : AppTheme.renaultSportHeaderStyle(
                            fontSize: isWide ? 24 : 19,
                            color: inkColor,
                          ),
                    upperCase: retro != null,
                  ),
                  if (nav.actionText.isNotEmpty &&
                      nav.actionText != nav.road) ...[
                    const SizedBox(height: 4),
                    _AnimatedLabelSwitcher(
                      text: nav.actionText,
                      textAlign: isWide ? TextAlign.left : TextAlign.center,
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 13,
                              color: accentColor,
                            )
                          : TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: accentColor,
                            ),
                      upperCase: retro != null,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment:
                        isWide ? WrapAlignment.start : WrapAlignment.center,
                    children: [
                      if (nav.formattedRemainingTime.isNotEmpty)
                        _TbtMetaChip(
                          icon: Icons.schedule_rounded,
                          label: nav.formattedRemainingTime,
                          retro: retro,
                          color: inkColor,
                        ),
                      if (nav.formattedTotalDistance.isNotEmpty)
                        _TbtMetaChip(
                          icon: Icons.straighten_rounded,
                          label: nav.formattedTotalDistance,
                          retro: retro,
                          color: inkColor,
                        ),
                      if (nav.estimatedArrival.isNotEmpty)
                        _TbtMetaChip(
                          icon: Icons.flag_rounded,
                          label: nav.estimatedArrival,
                          retro: retro,
                          color: accentColor,
                        ),
                    ],
                  ),
                  if (nav.destination.isNotEmpty &&
                      nav.destination != nav.road) ...[
                    const SizedBox(height: 8),
                    Text(
                      nav.destination,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: isWide ? TextAlign.left : TextAlign.center,
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 11,
                              color: mutedColor,
                            )
                          : TextStyle(fontSize: 12, color: mutedColor),
                    ),
                  ],
                ],
              );

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              headerBar,
              const SizedBox(height: 10),
              Expanded(
                child: isWide
                    ? Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: Center(child: arrowPanel),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            flex: 6,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: SingleChildScrollView(child: infoPanel),
                            ),
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            arrowPanel,
                            const SizedBox(height: 14),
                            infoPanel,
                          ],
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );

    if (retro != null) {
      return Container(
        decoration: BoxDecoration(
          color: retro.panel,
          border: Border.all(color: retro.ink, width: 1.8),
        ),
        child: cardChild,
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: cardChild,
    );
  }
}

class _AnimatedDistanceText extends StatelessWidget {
  final int meters;
  final double fontSize;
  final Color color;
  final bool isRetro;

  const _AnimatedDistanceText({
    required this.meters,
    required this.fontSize,
    required this.color,
    required this.isRetro,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: meters.toDouble()),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (_, value, __) {
        final formatted = OpenHeadunitNavGuidance.formatDistance(value.round());
        return Text(
          isRetro ? formatted.toUpperCase() : formatted,
          maxLines: 1,
          style: isRetro
              ? AppTheme.rsMatrixStyle(fontSize: fontSize, color: color)
              : AppTheme.telemetryNumericStyle(
                  fontSize: fontSize,
                  color: color,
                  fontWeight: FontWeight.w900,
                ),
        );
      },
    );
  }
}

class _AnimatedLabelSwitcher extends StatelessWidget {
  final String text;
  final TextStyle style;
  final TextAlign textAlign;
  final int maxLines;
  final bool upperCase;

  const _AnimatedLabelSwitcher({
    required this.text,
    required this.style,
    this.textAlign = TextAlign.center,
    this.maxLines = 1,
    this.upperCase = false,
  });

  @override
  Widget build(BuildContext context) {
    final display = upperCase ? text.toUpperCase() : text;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, anim) {
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.16),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        );
      },
      child: Text(
        display,
        key: ValueKey<String>(display),
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: style,
      ),
    );
  }
}

class _ApproachProgressBar extends StatelessWidget {
  final double progress;
  final Color color;
  final RsRetroPalette? retro;
  final double height;

  const _ApproachProgressBar({
    required this.progress,
    required this.color,
    required this.retro,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    if (retro != null) {
      const segments = 12;
      final activeCount = (clamped * segments).round().clamp(0, segments);
      return SizedBox(
        height: height,
        child: Row(
          children: List<Widget>.generate(segments, (i) {
            final filled = i < activeCount;
            return Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: EdgeInsets.only(right: i == segments - 1 ? 0 : 2),
                decoration: BoxDecoration(
                  color: filled ? color : Colors.transparent,
                  border: Border.all(
                    color: filled ? color : retro!.line,
                    width: 1.0,
                  ),
                ),
              ),
            );
          }),
        ),
      );
    }

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(height),
      ),
      alignment: Alignment.centerLeft,
      child: AnimatedFractionallySizedBox(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        widthFactor: clamped,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(height),
          ),
        ),
      ),
    );
  }
}

class _TbtMetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final RsRetroPalette? retro;
  final Color color;

  const _TbtMetaChip({
    required this.icon,
    required this.label,
    required this.retro,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: retro != null
            ? retro!.bg
            : RenaultSportPalette.cardInsetBg(context),
        borderRadius:
            retro != null ? BorderRadius.zero : BorderRadius.circular(10),
        border: Border.all(
          color: retro?.line ?? Theme.of(context).dividerColor,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            retro != null ? label.toUpperCase() : label,
            style: retro != null
                ? AppTheme.rsMatrixStyle(fontSize: 11, color: color)
                : AppTheme.telemetryNumericStyle(
                    fontSize: 12,
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
          ),
        ],
      ),
    );
  }
}

class _CompactTbtButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final RsRetroPalette? retro;
  final Color primary;
  final VoidCallback onPressed;

  const _CompactTbtButton({
    super.key,
    required this.icon,
    required this.label,
    required this.retro,
    required this.primary,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        backgroundColor: retro != null ? retro!.inverseBg : primary,
        foregroundColor: retro != null
            ? retro!.inverseFg
            : (isDark ? Colors.black : Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(8),
          side: retro != null
              ? BorderSide(color: retro!.ink, width: 1.4)
              : BorderSide.none,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 15),
      label: Text(
        label,
        style: retro != null
            ? AppTheme.rsMatrixStyle(fontSize: 10.5, color: retro!.inverseFg)
            : const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}
