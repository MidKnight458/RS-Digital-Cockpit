import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../map_track/map_providers.dart';
import '../../sensors/g_force_sensor_service.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/elm327_service.dart';
import '../providers/rs_readout_slots_provider.dart';
import '../providers/rs_trip_session_provider.dart';
import '../services/tactile_sound_service.dart';

/// Devuelve el estilo matricial 5x7 numérico del tema retro activo.
TextStyle rsReadingTextStyle(
  RsRetroPalette retro, {
  required double fontSize,
  Color? color,
}) {
  return AppTheme.rsMatrixStyle(
    fontSize: fontSize,
    color: color ?? retro.ink,
  );
}

/// Botón rectangular retro (`0 px`, borde 2 px, inversión total al presionar/activar).
class RsActionButton extends ConsumerWidget {
  final String label;
  final String? sublabel;
  final VoidCallback? onPressed;
  final bool active;
  final bool emphasizedBorder;
  final EdgeInsetsGeometry padding;
  final double? fontSize;

  const RsActionButton({
    super.key,
    required this.label,
    this.sublabel,
    this.onPressed,
    this.active = false,
    this.emphasizedBorder = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    this.fontSize,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final enabled = onPressed != null;
    final bgColor =
        active ? retro.inverseBg : (retro.useBezel ? retro.panel : retro.bg);
    final fgColor = active
        ? retro.inverseFg
        : (enabled ? retro.ink : retro.muted.withValues(alpha: 0.45));
    final borderColor =
        enabled ? retro.ink : retro.line.withValues(alpha: 0.55);

    return Material(
      color: bgColor,
      child: InkWell(
        onTap: enabled
            ? () {
                ref.read(tactileSoundProvider.notifier).playTap();
                onPressed!();
              }
            : null,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            border: Border.all(
              color: borderColor,
              width: emphasizedBorder ? 3.0 : 2.0,
            ),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: AppTheme.rsMatrixStyle(
                    fontSize: fontSize ?? 16,
                    color: fgColor,
                    height: 1.0,
                  ),
                ),
              ),
              if (sublabel != null && sublabel!.isNotEmpty) ...[
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    sublabel!.toUpperCase(),
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: AppTheme.rsMatrixStyle(
                      fontSize: 11,
                      color: fgColor,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Barra de sub-pestañas horizontales en estilo R.S. Monitor / Renault LCD.
class RsSubTabBar<T> extends ConsumerWidget {
  final List<({T value, String label})> items;
  final T selected;
  final ValueChanged<T> onSelect;

  const RsSubTabBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    return Row(
      children: items.asMap().entries.map((entry) {
        final idx = entry.key;
        final item = entry.value;
        final isSelected = item.value == selected;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: idx == items.length - 1 ? 0 : 8),
            child: InkWell(
              onTap: () {
                ref.read(tactileSoundProvider.notifier).playTap();
                onSelect(item.value);
              },
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: isSelected ? retro.inverseBg : retro.panel,
                  border: Border.all(
                    color: isSelected ? retro.inverseBg : retro.ink,
                    width: 2.0,
                  ),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label.toUpperCase(),
                    maxLines: 1,
                    style: AppTheme.rsMatrixStyle(
                      fontSize: 15,
                      color: isSelected ? retro.inverseFg : retro.ink,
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
}

/// Barra superior de Shift-Light de 10 segmentos (estilo R.S. Monitor).
class RsShiftLightBar extends StatelessWidget {
  final double rpm;
  final double shiftRpm;
  final bool rpmAvailable;

  const RsShiftLightBar({
    super.key,
    required this.rpm,
    required this.shiftRpm,
    required this.rpmAvailable,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final shiftActive = rpmAvailable && shiftRpm > 0 && rpm >= shiftRpm;

    final statusLabel = shiftRpm <= 0
        ? l10n.pick(
            'CONFIGURA RPM DE CAMBIO EN AJUSTES', 'SET SHIFT RPM IN SETTINGS')
        : !rpmAvailable
            ? '${l10n.pick('CAMBIO A', 'SHIFT AT')} ${shiftRpm.round()} RPM · ${l10n.pick('ESPERANDO RPM', 'WAITING FOR RPM')}'
            : shiftActive
                ? l10n.pick('SHIFT ↑ CAMBIO OPTIMO', 'SHIFT ↑')
                : '${rpm.round()} / ${shiftRpm.round()} RPM';

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: shiftActive ? retro.inverseBg : retro.panel,
        border: Border.all(
          color: shiftActive ? retro.inverseBg : retro.ink,
          width: 2.0,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 55,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                statusLabel,
                maxLines: 1,
                style: AppTheme.rsMatrixStyle(
                  fontSize: 15,
                  color: shiftActive ? retro.inverseFg : retro.ink,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 45,
            child: Row(
              children: List<Widget>.generate(10, (i) {
                final threshold = shiftRpm * (0.5 + i * 0.05);
                final lit = rpmAvailable && shiftRpm > 0 && rpm >= threshold;
                return Expanded(
                  child: Container(
                    height: 20,
                    margin: EdgeInsets.only(right: i == 9 ? 0 : 4),
                    decoration: BoxDecoration(
                      color: lit
                          ? (shiftActive ? retro.inverseFg : retro.accent)
                          : (shiftActive ? Colors.transparent : retro.panel),
                      border: Border.all(
                        color: shiftActive ? retro.inverseFg : retro.line,
                        width: 1.2,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

/// Barra horizontal con contorno fino, relleno sólido, marca punteada de promedio
/// y marca sólida de pico máximo/mínimo de viaje.
class RsHorizontalBarGauge extends StatelessWidget {
  final double? value;
  final double minScale;
  final double maxScale;
  final double? tripAverage;
  final double? tripPeak;
  final bool available;
  final double height;

  const RsHorizontalBarGauge({
    super.key,
    required this.value,
    required this.minScale,
    required this.maxScale,
    this.tripAverage,
    this.tripPeak,
    this.available = true,
    this.height = 24,
  });

  @override
  Widget build(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _RsHorizontalBarPainter(
          value: value,
          minScale: minScale,
          maxScale: maxScale,
          tripAverage: tripAverage,
          tripPeak: tripPeak,
          available: available,
          ink: retro.ink,
          line: retro.line,
        ),
      ),
    );
  }
}

class _RsHorizontalBarPainter extends CustomPainter {
  final double? value;
  final double minScale;
  final double maxScale;
  final double? tripAverage;
  final double? tripPeak;
  final bool available;
  final Color ink;
  final Color line;

  _RsHorizontalBarPainter({
    required this.value,
    required this.minScale,
    required this.maxScale,
    required this.tripAverage,
    required this.tripPeak,
    required this.available,
    required this.ink,
    required this.line,
  });

  double _norm(double v, double high) {
    final span = high - minScale;
    if (span <= 0) return 0.0;
    return ((v - minScale) / span).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    var high = maxScale;
    if (tripPeak != null && tripPeak! > high) high = tripPeak!;
    if (value != null && value! > high) high = value!;

    final rect = Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1);
    final borderPaint = Paint()
      ..color = available ? ink : line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    if (available) {
      canvas.drawRect(rect, borderPaint);
    } else {
      const dash = 4.0;
      const gap = 3.0;
      var x = rect.left;
      while (x < rect.right) {
        final nx = (x + dash).clamp(rect.left, rect.right);
        canvas.drawLine(Offset(x, rect.top), Offset(nx, rect.top), borderPaint);
        canvas.drawLine(
          Offset(x, rect.bottom),
          Offset(nx, rect.bottom),
          borderPaint,
        );
        x += dash + gap;
      }
      var y = rect.top;
      while (y < rect.bottom) {
        final ny = (y + dash).clamp(rect.top, rect.bottom);
        canvas.drawLine(
            Offset(rect.left, y), Offset(rect.left, ny), borderPaint);
        canvas.drawLine(
          Offset(rect.right, y),
          Offset(rect.right, ny),
          borderPaint,
        );
        y += dash + gap;
      }
    }

    final inner = rect.deflate(2.5);
    if (value != null && value!.isFinite && available && inner.width > 0) {
      final frac = _norm(value!, high);
      final fillRect = Rect.fromLTWH(
        inner.left,
        inner.top,
        inner.width * frac,
        inner.height,
      );
      canvas.drawRect(
        fillRect,
        Paint()..color = ink.withValues(alpha: 0.65),
      );
    }

    if (tripAverage != null && tripAverage!.isFinite && inner.width > 0) {
      final avgX = rect.left + rect.width * _norm(tripAverage!, high);
      final dotPaint = Paint()
        ..color = ink
        ..strokeWidth = 2.0;
      for (var y = rect.top; y < rect.bottom; y += 5) {
        canvas.drawLine(
          Offset(avgX, y),
          Offset(avgX, (y + 2.5).clamp(rect.top, rect.bottom)),
          dotPaint,
        );
      }
    }

    if (tripPeak != null && tripPeak!.isFinite && inner.width > 0) {
      final peakX = rect.left + rect.width * _norm(tripPeak!, high);
      canvas.drawLine(
        Offset(peakX, rect.top),
        Offset(peakX, rect.bottom),
        Paint()
          ..color = ink
          ..strokeWidth = 2.4,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RsHorizontalBarPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.tripAverage != tripAverage ||
        oldDelegate.tripPeak != tripPeak ||
        oldDelegate.available != available ||
        oldDelegate.ink != ink ||
        oldDelegate.line != line;
  }
}

/// Gráfica punteada 21x21 (±1 G) fiel al R.S. Monitor original con promedio punteado y pico discontinuo.
class RsDottedGForcePlot extends StatelessWidget {
  final GForceTelemetryState gState;
  final TripSessionState trip;
  final bool showLabels;

  const RsDottedGForcePlot({
    super.key,
    required this.gState,
    required this.trip,
    this.showLabels = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    return LayoutBuilder(
      builder: (context, constraints) {
        return CustomPaint(
          size: Size(constraints.maxWidth, constraints.maxHeight),
          painter: _RsDottedGPlotPainter(
            gState: gState,
            trip: trip,
            retro: retro,
            showLabels: showLabels,
            forwardLabel: l10n.pick('ACELERAR', 'FORWARD'),
            brakingLabel: l10n.pick('FRENADO', 'BRAKING'),
            leftLabel: l10n.pick('IZQ', 'LEFT'),
            rightLabel: l10n.pick('DER', 'RIGHT'),
          ),
        );
      },
    );
  }
}

class _RsDottedGPlotPainter extends CustomPainter {
  final GForceTelemetryState gState;
  final TripSessionState trip;
  final RsRetroPalette retro;
  final bool showLabels;
  final String forwardLabel;
  final String brakingLabel;
  final String leftLabel;
  final String rightLabel;

  _RsDottedGPlotPainter({
    required this.gState,
    required this.trip,
    required this.retro,
    required this.showLabels,
    required this.forwardLabel,
    required this.brakingLabel,
    required this.leftLabel,
    required this.rightLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 40 || size.height <= 40) return;

    final sidePad = showLabels ? 34.0 : 12.0;
    final topBottomPad = showLabels ? 22.0 : 12.0;
    final availW = (size.width - sidePad * 2).clamp(24.0, size.width);
    final availH = (size.height - topBottomPad * 2).clamp(24.0, size.height);
    final half = (availW < availH ? availW : availH) * 0.5;
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;

    final boxRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: half * 2,
      height: half * 2,
    );

    final linePaint = Paint()
      ..color = retro.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    if (retro.style == CockpitUiStyle.rsMonitor) {
      final dotPaint = Paint()..color = retro.line;
      for (var ix = -10; ix <= 10; ix++) {
        for (var iy = -10; iy <= 10; iy++) {
          final dx = cx + (ix * half / 10.0);
          final dy = cy + (iy * half / 10.0);
          canvas.drawRect(
              Rect.fromLTWH(dx - 0.8, dy - 0.8, 1.6, 1.6), dotPaint);
        }
      }
      canvas.drawRect(boxRect, linePaint);
    } else {
      canvas.drawCircle(Offset(cx, cy), half * 0.5, linePaint);
      canvas.drawCircle(Offset(cx, cy), half, linePaint);
    }

    canvas.drawLine(
      Offset(cx - half, cy),
      Offset(cx + half, cy),
      linePaint,
    );
    canvas.drawLine(
      Offset(cx, cy - half),
      Offset(cx, cy + half),
      linePaint,
    );

    if (showLabels) {
      void drawLabel(String text, Offset pos, TextAlign align) {
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: AppTheme.rsMatrixStyle(fontSize: 10.5, color: retro.ink),
          ),
          textAlign: align,
          textDirection: TextDirection.ltr,
        )..layout();
        final dx = align == TextAlign.center
            ? pos.dx - tp.width * 0.5
            : (align == TextAlign.right ? pos.dx - tp.width : pos.dx);
        tp.paint(canvas, Offset(dx, pos.dy - tp.height * 0.5));
      }

      drawLabel(forwardLabel, Offset(cx, boxRect.top - 11), TextAlign.center);
      drawLabel(
          brakingLabel, Offset(cx, boxRect.bottom + 11), TextAlign.center);
      drawLabel(leftLabel, Offset(boxRect.left - 5, cy), TextAlign.right);
      drawLabel(rightLabel, Offset(boxRect.right + 5, cy), TextAlign.left);
    }

    double clampG(double v) => v.clamp(-1.1, 1.1);
    Offset pointFor(double lat, double lon) => Offset(
          cx - clampG(lat) * half,
          cy - clampG(lon) * half,
        );

    // Caja discontinua de picos históricos y cruz punteada promedio del viaje
    final fwd = trip.forwardG;
    final lat = trip.lateralG;
    if (fwd.samples > 0 && lat.samples > 0) {
      final pTopLeft = pointFor(lat.max, fwd.max);
      final pBotRight = pointFor(lat.min, fwd.min);
      final peakRect = Rect.fromPoints(pTopLeft, pBotRight);
      final peakPaint = Paint()
        ..color = retro.ink
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;

      void drawDashedLine(Offset a, Offset b) {
        final dist = (b - a).distance;
        if (dist <= 1) return;
        final dir = (b - a) / dist;
        var d = 0.0;
        while (d < dist) {
          final end = (d + 5.0).clamp(0.0, dist);
          canvas.drawLine(a + dir * d, a + dir * end, peakPaint);
          d += 9.0;
        }
      }

      drawDashedLine(peakRect.topLeft, peakRect.topRight);
      drawDashedLine(peakRect.topRight, peakRect.bottomRight);
      drawDashedLine(peakRect.bottomRight, peakRect.bottomLeft);
      drawDashedLine(peakRect.bottomLeft, peakRect.topLeft);

      final avgPt = pointFor(lat.average, fwd.average);
      final avgDotPaint = Paint()
        ..color = retro.ink
        ..strokeWidth = 1.3;
      for (var x = boxRect.left; x < boxRect.right; x += 6) {
        canvas.drawLine(
          Offset(x, avgPt.dy),
          Offset((x + 2).clamp(boxRect.left, boxRect.right), avgPt.dy),
          avgDotPaint,
        );
      }
      for (var y = boxRect.top; y < boxRect.bottom; y += 6) {
        canvas.drawLine(
          Offset(avgPt.dx, y),
          Offset(avgPt.dx, (y + 2).clamp(boxRect.top, boxRect.bottom)),
          avgDotPaint,
        );
      }
      canvas.drawRect(
        Rect.fromCenter(center: avgPt, width: 9, height: 9),
        Paint()
          ..color = retro.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    // Estela reciente
    if (gState.trailPoints.length >= 2) {
      final trailPaint = Paint()
        ..color = retro.ink.withValues(alpha: 0.45)
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;
      final path = Path();
      for (var i = 0; i < gState.trailPoints.length; i++) {
        final tp = gState.trailPoints[i];
        final offset = pointFor(tp.x, tp.y);
        if (i == 0) {
          path.moveTo(offset.dx, offset.dy);
        } else {
          path.lineTo(offset.dx, offset.dy);
        }
      }
      canvas.drawPath(path, trailPaint);
    }

    // Punto vivo cuadrado (R.S. Monitor) o circular (Renault LCD)
    final live = pointFor(gState.lateralG, gState.longitudinalG);
    if (retro.style == CockpitUiStyle.rsMonitor) {
      canvas.drawRect(
        Rect.fromCenter(center: live, width: 10, height: 10),
        Paint()..color = retro.ink,
      );
    } else {
      canvas.drawCircle(live, 5.5, Paint()..color = retro.ink);
    }
  }

  @override
  bool shouldRepaint(covariant _RsDottedGPlotPainter oldDelegate) {
    return oldDelegate.gState != gState ||
        oldDelegate.trip != trip ||
        oldDelegate.retro != retro;
  }
}

/// Tarjeta retro editable mediante pulsación sostenida de 3 segundos
/// con barra de progreso animada en el borde inferior.
class RsHoldableReadingCard extends ConsumerStatefulWidget {
  final String slotId;
  final RsMetricId defaultMetric;
  final Widget Function(
    BuildContext context,
    RsRetroPalette retro,
    RsMetricId activeMetric,
    RsEvaluatedMetric evaluated,
  ) builder;
  final EdgeInsetsGeometry padding;

  const RsHoldableReadingCard({
    super.key,
    required this.slotId,
    required this.defaultMetric,
    required this.builder,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  });

  @override
  ConsumerState<RsHoldableReadingCard> createState() =>
      _RsHoldableReadingCardState();
}

class _RsHoldableReadingCardState extends ConsumerState<RsHoldableReadingCard>
    with SingleTickerProviderStateMixin {
  static const Duration _holdDuration = Duration(seconds: 3);

  late final AnimationController _holdCtrl;
  Offset? _downPosition;
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    _holdCtrl = AnimationController(vsync: this, duration: _holdDuration);
    _holdCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && _holding && mounted) {
        _cancelHold();
        ref.read(tactileSoundProvider.notifier).playTap();
        showRsMetricPickerDialog(
          context,
          ref,
          slotId: widget.slotId,
          defaultMetric: widget.defaultMetric,
        );
      }
    });
  }

  @override
  void dispose() {
    _holdCtrl.dispose();
    super.dispose();
  }

  void _startHold(Offset globalPos) {
    _downPosition = globalPos;
    if (!_holding) {
      setState(() => _holding = true);
    }
    _holdCtrl.forward(from: 0.0);
  }

  void _cancelHold() {
    _downPosition = null;
    _holdCtrl.stop();
    _holdCtrl.value = 0.0;
    if (_holding && mounted) {
      setState(() => _holding = false);
    } else {
      _holding = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final slots = ref.watch(rsReadoutSlotsProvider);
    final activeMetric = slots[widget.slotId] ?? widget.defaultMetric;

    final obdAdapter = ref.watch(obdConnectionModeProvider);
    final frameAsync = ref.watch(obdTelemetryStreamProvider);
    final frame = frameAsync.valueOrNull;
    final obdActive = frame != null &&
        (frame.isSimulator ||
            obdAdapter.linkStatus == ObdLinkStatus.connectedEcuReady);
    final gState = ref.watch(gForceSensorProvider);
    final sprint = ref.watch(zeroToHundredSprintProvider);
    final trip = ref.watch(tripSessionProvider);
    final track = ref.watch(trackMapTelemetryProvider);

    final speedSourceMode = ref.watch(
      appSettingsProvider.select((s) => s.speedSourceMode),
    );
    final evaluated = RsMetricCatalog.evaluate(
      metric: activeMetric,
      frame: frame,
      obdActive: obdActive,
      isUsbTransport: obdAdapter.isUsbTransport,
      speedSourceMode: speedSourceMode,
      gState: gState,
      sprint: sprint,
      trip: trip,
      track: track,
      l10n: l10n,
    );

    final borderColor =
        retro.style == CockpitUiStyle.rsMonitor ? retro.ink : retro.line;

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _startHold(e.position),
      onPointerMove: (e) {
        final start = _downPosition;
        if (start != null && (e.position - start).distance > 24.0) {
          _cancelHold();
        }
      },
      onPointerUp: (_) => _cancelHold(),
      onPointerCancel: (_) => _cancelHold(),
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            height: double.infinity,
            padding: widget.padding,
            decoration: BoxDecoration(
              color: retro.panel,
              border: Border.all(
                color: _holding ? retro.accent : borderColor,
                width: _holding ? 2.0 : 1.2,
              ),
            ),
            child: widget.builder(context, retro, activeMetric, evaluated),
          ),
          if (_holding)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedBuilder(
                animation: _holdCtrl,
                builder: (_, __) {
                  return LinearProgressIndicator(
                    value: _holdCtrl.value,
                    minHeight: 4,
                    backgroundColor: Colors.transparent,
                    valueColor: AlwaysStoppedAnimation<Color>(retro.ink),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Diálogo selector de métrica para reemplazar cualquier tarjeta en modo R.S.
Future<void> showRsMetricPickerDialog(
  BuildContext context,
  WidgetRef ref, {
  required String slotId,
  required RsMetricId defaultMetric,
}) async {
  final l10n = context.l10n;
  final current = ref.read(rsReadoutSlotsProvider)[slotId] ?? defaultMetric;
  final obdAdapter = ref.read(obdConnectionModeProvider);
  final frame = ref.read(obdTelemetryStreamProvider).valueOrNull;
  final obdActive = frame != null &&
      (frame.isSimulator ||
          obdAdapter.linkStatus == ObdLinkStatus.connectedEcuReady);
  final gState = ref.read(gForceSensorProvider);
  final sprint = ref.read(zeroToHundredSprintProvider);
  final trip = ref.read(tripSessionProvider);
  final track = ref.read(trackMapTelemetryProvider);
  final speedSourceMode = ref.read(appSettingsProvider).speedSourceMode;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      var availableOnly = false;
      final retro = RsRetroPalette.maybeOf(ctx) ?? RsRetroPalette.rsMonitor;
      return StatefulBuilder(
        builder: (ctx, setState) {
          final filtered = RsMetricId.values.where((metric) {
            if (!availableOnly) return true;
            return RsMetricCatalog.evaluate(
              metric: metric,
              frame: frame,
              obdActive: obdActive,
              isUsbTransport: obdAdapter.isUsbTransport,
              speedSourceMode: speedSourceMode,
              gState: gState,
              sprint: sprint,
              trip: trip,
              track: track,
              l10n: l10n,
            ).available;
          }).toList();

          return AlertDialog(
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.pick('CAMBIAR LECTURA', 'CHANGE READING'),
                    style:
                        AppTheme.rsMatrixStyle(fontSize: 18, color: retro.ink),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(tactileSoundProvider.notifier).playTap();
                    Navigator.of(ctx).pop();
                  },
                  child: Text(l10n.pick('CERRAR', 'CLOSE')),
                ),
              ],
            ),
            content: SizedBox(
              width: 560,
              height: 400,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: RsActionButton(
                          label: l10n.pick('TODAS', 'ALL'),
                          active: !availableOnly,
                          fontSize: 13,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          onPressed: () =>
                              setState(() => availableOnly = false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: RsActionButton(
                          label: l10n.pick('DISPONIBLES', 'AVAILABLE'),
                          active: availableOnly,
                          fontSize: 13,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          onPressed: () => setState(() => availableOnly = true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: RsActionButton(
                            label:
                                '${l10n.pick('ORIGINAL', 'ORIGINAL')}: ${defaultMetric.localizedLabel(l10n)}',
                            sublabel: defaultMetric.unit,
                            active: ref.read(rsReadoutSlotsProvider)[slotId] ==
                                null,
                            fontSize: 14,
                            onPressed: () async {
                              await ref
                                  .read(rsReadoutSlotsProvider.notifier)
                                  .resetSlot(slotId);
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            },
                          ),
                        ),
                        ...filtered.map((metric) {
                          final isCurrent = metric == current &&
                              ref.read(rsReadoutSlotsProvider)[slotId] != null;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: RsActionButton(
                              label: metric.localizedLabel(l10n),
                              sublabel:
                                  '${metric.localizedGroup(l10n)} · ${metric.unit}',
                              active: isCurrent,
                              fontSize: 14,
                              onPressed: () async {
                                await ref
                                    .read(rsReadoutSlotsProvider.notifier)
                                    .setSlot(slotId, metric);
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Diálogo selector de estilo global (Moderno, R.S. Monitor, Renault LCD).
Future<void> showRsStylePickerDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = context.l10n;
  final retro = RsRetroPalette.maybeOf(context);
  final ink = retro?.ink ?? Theme.of(context).colorScheme.primary;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return Consumer(
        builder: (ctx, dialogRef, _) {
          final currentStyle = dialogRef.watch(cockpitUiStyleProvider);
          final currentTheme = dialogRef.watch(themeModeProvider);
          final rsColors = dialogRef.watch(rsMonitorColorsProvider);
          final dialogRetro = RsRetroPalette.maybeOf(ctx);
          final dialogInk =
              dialogRetro?.ink ?? Theme.of(ctx).colorScheme.primary;

          return AlertDialog(
            title: Text(
              l10n.pick('ESTILO Y TEMA', 'STYLE & THEME'),
              style: dialogRetro != null
                  ? AppTheme.rsMatrixStyle(fontSize: 18, color: dialogInk)
                  : null,
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...CockpitUiStyle.values.map((style) {
                      final selected = style == currentStyle;
                      final swatches = style == CockpitUiStyle.rsMonitor
                          ? <Color>[
                              rsColors.darkBg,
                              rsColors.darkInk,
                              rsColors.lightBg,
                            ]
                          : style.swatchColors;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          onTap: () async {
                            dialogRef
                                .read(tactileSoundProvider.notifier)
                                .playTap();
                            await dialogRef
                                .read(cockpitUiStyleProvider.notifier)
                                .setStyle(style);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: selected && dialogRetro != null
                                  ? dialogRetro.inverseBg
                                  : Theme.of(ctx).colorScheme.surface,
                              borderRadius: dialogRetro != null
                                  ? BorderRadius.zero
                                  : BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? dialogInk
                                    : Theme.of(ctx).dividerColor,
                                width: selected ? 2.2 : 1.2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    ...swatches.map(
                                      (c) => Container(
                                        width: 18,
                                        height: 14,
                                        decoration: BoxDecoration(
                                          color: c,
                                          border: Border.all(
                                            color: Colors.black26,
                                            width: 0.6,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        style.localizedLabel(l10n),
                                        style: dialogRetro != null
                                            ? AppTheme.rsMatrixStyle(
                                                fontSize: 16,
                                                color: selected
                                                    ? dialogRetro.inverseFg
                                                    : dialogInk,
                                              )
                                            : AppTheme.renaultSportHeaderStyle(
                                                fontSize: 15,
                                                color: ink,
                                              ),
                                      ),
                                    ),
                                    if (selected)
                                      Icon(
                                        Icons.check_rounded,
                                        size: 18,
                                        color: selected && dialogRetro != null
                                            ? dialogRetro.inverseFg
                                            : dialogInk,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  style.localizedDetail(l10n),
                                  style: (dialogRetro != null
                                      ? AppTheme.rsMatrixStyle(
                                          fontSize: 11,
                                          color: selected
                                              ? dialogRetro.inverseFg
                                              : dialogRetro.muted,
                                        )
                                      : TextStyle(
                                          fontSize: 12,
                                          color: RenaultSportPalette.subtleText(
                                              ctx),
                                        )),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 4),
                    Text(
                      l10n.pick('TEMA DE ILUMINACIÓN', 'LIGHTING THEME'),
                      style: dialogRetro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 12, color: dialogRetro.muted)
                          : AppTheme.renaultSportHeaderStyle(
                              fontSize: 12, color: ink),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final entry in <(ThemeMode, String)>[
                          (ThemeMode.system, 'AUTO'),
                          (ThemeMode.dark, l10n.pick('OSCURO', 'DARK')),
                          (ThemeMode.light, l10n.pick('CLARO', 'LIGHT')),
                        ]) ...[
                          if (entry.$1 != ThemeMode.system)
                            const SizedBox(width: 6),
                          Expanded(
                            child: dialogRetro != null
                                ? RsActionButton(
                                    label: entry.$2,
                                    active: currentTheme == entry.$1,
                                    fontSize: 12.5,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                    onPressed: () => dialogRef
                                        .read(themeModeProvider.notifier)
                                        .setThemeMode(entry.$1),
                                  )
                                : InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () {
                                      dialogRef
                                          .read(tactileSoundProvider.notifier)
                                          .playTap();
                                      dialogRef
                                          .read(themeModeProvider.notifier)
                                          .setThemeMode(entry.$1);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                        horizontal: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: currentTheme == entry.$1
                                            ? Theme.of(ctx).colorScheme.primary
                                            : Theme.of(ctx).colorScheme.surface,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: currentTheme == entry.$1
                                              ? Theme.of(ctx)
                                                  .colorScheme
                                                  .primary
                                              : Theme.of(ctx).dividerColor,
                                          width: currentTheme == entry.$1
                                              ? 2.0
                                              : 1.2,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        entry.$2,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.telemetryNumericStyle(
                                          fontSize: 12.5,
                                          color: currentTheme == entry.$1
                                              ? Theme.of(ctx)
                                                  .colorScheme
                                                  .onPrimary
                                              : Theme.of(ctx)
                                                  .colorScheme
                                                  .onSurface,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (dialogRetro != null)
                      RsActionButton(
                        label: l10n.pick(
                          'PERSONALIZAR COLORES RGB',
                          'CUSTOMIZE RGB COLORS',
                        ),
                        fontSize: 12.5,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          if (context.mounted) {
                            showRsMonitorColorCustomizerDialog(context, ref);
                          }
                        },
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: () {
                          ref.read(tactileSoundProvider.notifier).playTap();
                          Navigator.of(ctx).pop();
                          if (context.mounted) {
                            showRsMonitorColorCustomizerDialog(context, ref);
                          }
                        },
                        icon: const Icon(Icons.palette_outlined, size: 17),
                        label: Text(
                          l10n.pick(
                            'PERSONALIZAR COLORES R.S. MONITOR (RGB)',
                            'CUSTOMIZE R.S. MONITOR COLORS (RGB)',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(l10n.pick('CERRAR', 'CLOSE')),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Presets cromáticos oficiales disponibles en el selector RGB de **R.S. Monitor**.
const List<({String label, Color darkBg, Color darkInk})>
    rsMonitorColorPresets = <({String label, Color darkBg, Color darkInk})>[
  (
    label: 'NARANJA OEM',
    darkBg: Color(0xFF000000),
    darkInk: Color(0xFFFF411A),
  ),
  (
    label: 'ÁMBAR VDO',
    darkBg: Color(0xFF0D0902),
    darkInk: Color(0xFFFFB000),
  ),
  (
    label: 'BLANCO / NEGRO',
    darkBg: Color(0xFF050505),
    darkInk: Color(0xFFF8FAFC),
  ),
];

/// Diálogo interactivo RGB para personalizar los colores de **R.S. Monitor** (Oscuro y Claro).
Future<void> showRsMonitorColorCustomizerDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = context.l10n;
  var editingDark = Theme.of(context).brightness == Brightness.dark;
  var editingInk = true;

  unawaited(ref.read(rsMonitorSyncedPresetProvider.notifier).syncNow());

  const presets = rsMonitorColorPresets;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return Consumer(
            builder: (ctx, dialogRef, _) {
              final colors = dialogRef.watch(rsMonitorColorsProvider);
              final notifier = dialogRef.read(rsMonitorColorsProvider.notifier);
              final syncedState =
                  dialogRef.watch(rsMonitorSyncedPresetProvider);
              final syncedPreset = syncedState.preset;
              final dialogRetro = RsRetroPalette.maybeOf(ctx);
              final primary =
                  dialogRetro?.ink ?? Theme.of(ctx).colorScheme.primary;
              final onSurface = Theme.of(ctx).colorScheme.onSurface;

              final activeBg = editingDark ? colors.darkBg : colors.lightBg;
              final activeInk = editingDark ? colors.darkInk : colors.lightInk;
              final activeColor = editingInk ? activeInk : activeBg;

              final r = (activeColor.r * 255).round().clamp(0, 255);
              final g = (activeColor.g * 255).round().clamp(0, 255);
              final b = (activeColor.b * 255).round().clamp(0, 255);
              final lowContrast =
                  (activeBg.computeLuminance() - activeInk.computeLuminance())
                          .abs() <
                      0.16;

              void applyColor(Color next) {
                if (editingDark) {
                  if (editingInk) {
                    notifier.setDarkInk(next);
                  } else {
                    notifier.setDarkBg(next);
                  }
                } else {
                  if (editingInk) {
                    notifier.setLightInk(next);
                  } else {
                    notifier.setLightBg(next);
                  }
                }
              }

              Widget selectorBtn({
                required String label,
                required bool selected,
                required VoidCallback onTap,
                Color? swatch,
              }) {
                if (dialogRetro != null) {
                  return Expanded(
                    child: InkWell(
                      onTap: () {
                        dialogRef.read(tactileSoundProvider.notifier).playTap();
                        onTap();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? dialogRetro.inverseBg
                              : dialogRetro.panel,
                          border: Border.all(
                            color:
                                selected ? dialogRetro.ink : dialogRetro.line,
                            width: selected ? 2.0 : 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (swatch != null) ...[
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: swatch,
                                  border: Border.all(
                                    color: selected
                                        ? dialogRetro.inverseFg
                                        : dialogRetro.ink,
                                    width: 1.0,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.rsMatrixStyle(
                                  fontSize: 11.5,
                                  color: selected
                                      ? dialogRetro.inverseFg
                                      : dialogRetro.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      dialogRef.read(tactileSoundProvider.notifier).playTap();
                      onTap();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? primary
                            : Theme.of(ctx).colorScheme.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              selected ? primary : Theme.of(ctx).dividerColor,
                          width: selected ? 1.8 : 1.1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (swatch != null) ...[
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: swatch,
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(
                                  color: Colors.black26,
                                  width: 0.8,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? Theme.of(ctx).colorScheme.onPrimary
                                    : onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              Widget rgbSliderRow(
                String channel,
                int val,
                Color sliderAccent,
                ValueChanged<int> onChanged,
              ) {
                return Row(
                  children: [
                    SizedBox(
                      width: 18,
                      child: Text(
                        channel,
                        style: dialogRetro != null
                            ? AppTheme.rsMatrixStyle(
                                fontSize: 13, color: dialogRetro.ink)
                            : AppTheme.telemetryNumericStyle(
                                fontSize: 13,
                                color: sliderAccent,
                              ),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(ctx).copyWith(
                          activeTrackColor: dialogRetro?.ink ?? sliderAccent,
                          inactiveTrackColor: dialogRetro?.line,
                          thumbColor: dialogRetro?.ink ?? sliderAccent,
                          trackHeight: 6,
                        ),
                        child: Slider(
                          value: val.toDouble(),
                          min: 0,
                          max: 255,
                          divisions: 255,
                          onChanged: (v) => onChanged(v.round().clamp(0, 255)),
                          onChangeEnd: (_) => TactileSoundHook.playTap(),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 34,
                      child: Text(
                        '$val',
                        textAlign: TextAlign.right,
                        style: dialogRetro != null
                            ? AppTheme.rsMatrixStyle(
                                fontSize: 12, color: dialogRetro.ink)
                            : AppTheme.telemetryNumericStyle(
                                fontSize: 12,
                                color: onSurface,
                              ),
                      ),
                    ),
                  ],
                );
              }

              return AlertDialog(
                title: Text(
                  l10n.pick(
                    'COLORES R.S. MONITOR (RGB)',
                    'R.S. MONITOR COLORS (RGB)',
                  ),
                  style: dialogRetro != null
                      ? AppTheme.rsMatrixStyle(
                          fontSize: 16, color: dialogRetro.ink)
                      : null,
                ),
                content: SizedBox(
                  width: 500,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            selectorBtn(
                              label: l10n.pick('MODO OSCURO', 'DARK MODE'),
                              selected: editingDark,
                              onTap: () => setState(() => editingDark = true),
                            ),
                            const SizedBox(width: 8),
                            selectorBtn(
                              label: l10n.pick('MODO CLARO', 'LIGHT MODE'),
                              selected: !editingDark,
                              onTap: () => setState(() => editingDark = false),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            selectorBtn(
                              label:
                                  '${l10n.pick('TINTA', 'INK')} ${RsMonitorCustomColors.toHexRgb(activeInk)}',
                              swatch: activeInk,
                              selected: editingInk,
                              onTap: () => setState(() => editingInk = true),
                            ),
                            const SizedBox(width: 8),
                            selectorBtn(
                              label:
                                  '${l10n.pick('FONDO', 'BG')} ${RsMonitorCustomColors.toHexRgb(activeBg)}',
                              swatch: activeBg,
                              selected: !editingInk,
                              onTap: () => setState(() => editingInk = false),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: activeBg,
                            border: Border.all(color: activeInk, width: 2.0),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      editingDark
                                          ? 'R.S. MONITOR (${l10n.pick('OSCURO', 'DARK')})'
                                          : 'R.S. MONITOR (${l10n.pick('CLARO', 'LIGHT')})',
                                      style: AppTheme.rsMatrixStyle(
                                        fontSize: 13.5,
                                        color: activeInk,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '6750 RPM · 90 °C · ${RsMonitorCustomColors.toHexRgb(activeInk)}',
                                      style: AppTheme.rsMatrixStyle(
                                        fontSize: 11,
                                        color: Color.lerp(
                                              activeBg,
                                              activeInk,
                                              0.78,
                                            ) ??
                                            activeInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 32,
                                height: 32,
                                color: activeInk,
                                alignment: Alignment.center,
                                child: Text(
                                  '3',
                                  style: AppTheme.rsMatrixStyle(
                                    fontSize: 18,
                                    color: activeBg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (lowContrast) ...[
                          const SizedBox(height: 6),
                          Text(
                            l10n.pick(
                              'Contraste bajo entre fondo y tinta; ajusta RGB para mejor lectura.',
                              'Low contrast between background and ink; adjust RGB for legibility.',
                            ),
                            style: TextStyle(
                              fontSize: 11,
                              color: dialogRetro?.accent ??
                                  RenaultSportPalette.accentGold(ctx),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        rgbSliderRow(
                          'R',
                          r,
                          const Color(0xFFEF4444),
                          (nextR) =>
                              applyColor(Color.fromARGB(255, nextR, g, b)),
                        ),
                        rgbSliderRow(
                          'G',
                          g,
                          const Color(0xFF22C55E),
                          (nextG) =>
                              applyColor(Color.fromARGB(255, r, nextG, b)),
                        ),
                        rgbSliderRow(
                          'B',
                          b,
                          const Color(0xFF38BDF8),
                          (nextB) =>
                              applyColor(Color.fromARGB(255, r, g, nextB)),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ...presets.map((p) {
                              final pBg = editingDark ? p.darkBg : p.darkInk;
                              final pInk = editingDark ? p.darkInk : p.darkBg;
                              return InkWell(
                                onTap: () {
                                  dialogRef
                                      .read(tactileSoundProvider.notifier)
                                      .playTap();
                                  if (editingDark) {
                                    notifier.setDarkBg(pBg);
                                    notifier.setDarkInk(pInk);
                                  } else {
                                    notifier.setLightBg(pBg);
                                    notifier.setLightInk(pInk);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: pBg,
                                    border: Border.all(color: pInk, width: 1.4),
                                  ),
                                  child: Text(
                                    p.label,
                                    style: AppTheme.rsMatrixStyle(
                                      fontSize: 10.5,
                                      color: pInk,
                                    ),
                                  ),
                                ),
                              );
                            }),
                            if (syncedPreset != null)
                              Builder(
                                builder: (_) {
                                  final myBg = editingDark
                                      ? syncedPreset.colors.darkBg
                                      : syncedPreset.colors.lightBg;
                                  final myInk = editingDark
                                      ? syncedPreset.colors.darkInk
                                      : syncedPreset.colors.lightInk;
                                  return InkWell(
                                    onTap: () {
                                      dialogRef
                                          .read(tactileSoundProvider.notifier)
                                          .playTap();
                                      notifier.applyColors(syncedPreset.colors);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: myBg,
                                        border: Border.all(
                                          color: myInk,
                                          width: 1.8,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            syncedPreset.syncedToCloud
                                                ? Icons.cloud_done_rounded
                                                : Icons.cloud_off_rounded,
                                            size: 12,
                                            color: myInk,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            l10n.pick('MI PRESET', 'MY PRESET'),
                                            style: AppTheme.rsMatrixStyle(
                                              fontSize: 10.5,
                                              color: myInk,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () {
                            dialogRef
                                .read(tactileSoundProvider.notifier)
                                .playTap();
                            dialogRef
                                .read(rsMonitorSyncedPresetProvider.notifier)
                                .savePreset(colors);
                          },
                          icon: const Icon(
                            Icons.bookmark_add_outlined,
                            size: 16,
                          ),
                          label: Text(
                            l10n.pick(
                              'GUARDAR EN MI PRESET',
                              'SAVE TO MY PRESET',
                            ),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          syncedState.isSyncing
                              ? l10n.pick(
                                  'Sincronizando preset con la nube...',
                                  'Syncing preset with cloud...',
                                )
                              : (syncedState.statusMessage ??
                                  l10n.pick(
                                    'Guarda tus colores Oscuro y Claro actuales para sincronizarlos entre dispositivos.',
                                    'Save your current Dark & Light colors to sync across devices.',
                                  )),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: dialogRetro?.muted ??
                                Theme.of(ctx)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.72),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  dialogRef
                                      .read(tactileSoundProvider.notifier)
                                      .playTap();
                                  notifier.applyInvertedFromDark();
                                },
                                child: Text(
                                  l10n.pick(
                                    'INVERTIR A CLARO',
                                    'INVERT TO LIGHT',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  dialogRef
                                      .read(tactileSoundProvider.notifier)
                                      .playTap();
                                  notifier.resetDefaults();
                                },
                                child: Text(
                                  l10n.pick('RESTAURAR', 'RESET'),
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(l10n.pick('LISTO', 'DONE')),
                  ),
                ],
              );
            },
          );
        },
      );
    },
  );
}
