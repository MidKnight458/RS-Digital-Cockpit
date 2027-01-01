import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';

/// Trama parseada del `EventChannel` de espectro FFT en tiempo real (`Visualizer(0)`).
class RealtimeSpectrumFrame {
  final List<double> bands;
  final bool hasLiveSignal;

  const RealtimeSpectrumFrame({
    required this.bands,
    required this.hasLiveSignal,
  });
}

/// Parsea una trama nativa FFT (`Float64List` / `List<num>` con bandera opcional de señal viva).
RealtimeSpectrumFrame? parseRealtimeSpectrumEvent(
  dynamic event, {
  int expectedBands = 20,
}) {
  if (event is! List || expectedBands <= 0 || event.length < expectedBands) {
    return null;
  }
  final bands = List<double>.filled(expectedBands, 0.0);
  var anyEnergy = false;
  for (var i = 0; i < expectedBands; i++) {
    final raw = event[i];
    if (raw is! num || !raw.isFinite) return null;
    final v = raw.toDouble().clamp(0.0, 1.0);
    bands[i] = v;
    if (v > 0.02) anyEnergy = true;
  }
  var hasLiveSignal = anyEnergy;
  if (event.length > expectedBands) {
    final flag = event[expectedBands];
    if (flag is num && flag.isFinite) {
      hasLiveSignal = flag.toDouble() >= 0.5;
    }
  }
  return RealtimeSpectrumFrame(bands: bands, hasLiveSignal: hasLiveSignal);
}

/// Bus compartido con conteo de referencias para mantener activo `EventChannel`
/// y `Visualizer(0)` al cambiar de tema (RS Moderno <-> R.S. Monitor / Claro <-> Oscuro)
/// sin disparar cancelaciones ni caída temporal al respaldo sintético.
class _SharedAudioSpectrumBus {
  static const EventChannel _channel =
      EventChannel('com.renaultsport.clio172/audio_spectrum');
  static const int _maxBars = 20;
  static const int _liveSignalTimeoutMs = 1400;
  static const Duration _defaultReleaseDebounce = Duration(milliseconds: 200);

  static final _SharedAudioSpectrumBus instance = _SharedAudioSpectrumBus._();

  _SharedAudioSpectrumBus._();

  final StreamController<RealtimeSpectrumFrame> _broadcast =
      StreamController<RealtimeSpectrumFrame>.broadcast();

  StreamSubscription<dynamic>? _platformSub;
  Timer? _releaseTimer;
  int _activeListeners = 0;
  RealtimeSpectrumFrame? _lastFrame;
  DateTime? _lastLiveSignalAt;

  StreamSubscription<RealtimeSpectrumFrame> acquire(
    void Function(RealtimeSpectrumFrame frame) onFrame, {
    Duration releaseDebounce = _defaultReleaseDebounce,
  }) {
    _releaseTimer?.cancel();
    _releaseTimer = null;
    _activeListeners++;

    if (_platformSub == null) {
      try {
        _platformSub = _channel.receiveBroadcastStream().listen(
          (dynamic event) {
            final frame =
                parseRealtimeSpectrumEvent(event, expectedBands: _maxBars);
            if (frame == null) return;
            if (frame.hasLiveSignal) {
              _lastFrame = frame;
              _lastLiveSignalAt = DateTime.now();
            }
            if (!_broadcast.isClosed) {
              _broadcast.add(frame);
            }
          },
          onError: (_) {
            _lastLiveSignalAt = null;
          },
          cancelOnError: false,
        );
      } catch (_) {
        _lastLiveSignalAt = null;
      }
    }

    final inner = _broadcast.stream.listen(onFrame);
    final lastAt = _lastLiveSignalAt;
    if (_lastFrame != null &&
        lastAt != null &&
        DateTime.now().difference(lastAt).inMilliseconds <=
            _liveSignalTimeoutMs) {
      onFrame(_lastFrame!);
    }

    return _AcquiredSpectrumHandle(
      inner: inner,
      onCancel: () => _release(releaseDebounce),
    );
  }

  void _release(Duration releaseDebounce) {
    if (_activeListeners > 0) {
      _activeListeners--;
    }
    if (_activeListeners == 0 && _platformSub != null) {
      _releaseTimer?.cancel();
      _releaseTimer = Timer(releaseDebounce, () {
        if (_activeListeners == 0) {
          final sub = _platformSub;
          _platformSub = null;
          _lastLiveSignalAt = null;
          _lastFrame = null;
          unawaited(sub?.cancel());
        }
      });
    }
  }

  void resetForTest() {
    _releaseTimer?.cancel();
    _releaseTimer = null;
    final sub = _platformSub;
    _platformSub = null;
    unawaited(sub?.cancel());
    _activeListeners = 0;
    _lastFrame = null;
    _lastLiveSignalAt = null;
  }
}

class _AcquiredSpectrumHandle
    implements StreamSubscription<RealtimeSpectrumFrame> {
  final StreamSubscription<RealtimeSpectrumFrame> _inner;
  final VoidCallback _onCancel;
  bool _cancelled = false;

  _AcquiredSpectrumHandle({
    required StreamSubscription<RealtimeSpectrumFrame> inner,
    required VoidCallback onCancel,
  })  : _inner = inner,
        _onCancel = onCancel;

  @override
  Future<void> cancel() {
    if (_cancelled) return Future<void>.value();
    _cancelled = true;
    final fut = _inner.cancel();
    _onCancel();
    return fut;
  }

  @override
  Future<E> asFuture<E>([E? futureValue]) => _inner.asFuture(futureValue);

  @override
  bool get isPaused => _inner.isPaused;

  @override
  void onData(void Function(RealtimeSpectrumFrame data)? handleData) =>
      _inner.onData(handleData);

  @override
  void onDone(void Function()? handleDone) => _inner.onDone(handleDone);

  @override
  void onError(Function? handleError) => _inner.onError(handleError);

  @override
  void pause([Future<void>? resumeSignal]) => _inner.pause(resumeSignal);

  @override
  void resume() => _inner.resume();
}

/// Reinicia el bus compartido de espectro FFT entre pruebas unitarias/widget.
@visibleForTesting
void resetSharedAudioSpectrumBusForTest() {
  _SharedAudioSpectrumBus.instance.resetForTest();
}

/// Calcula bandas de espectro sintéticas reactivas al estado de reproducción y volumen
/// (respaldo automático cuando falta `RECORD_AUDIO` o el audio pasa por hardware externo).
List<double> computeSpectrumBands({
  required int barCount,
  required double timeSec,
  required double volumeGain,
  required int trackSeed,
}) {
  if (barCount <= 0) return const <double>[];
  final gain = volumeGain.isFinite ? volumeGain.clamp(0.0, 1.0) : 0.0;
  final out = List<double>.filled(barCount, 0.0);
  if (gain <= 0.01) return out;

  final seedPhase = ((trackSeed.abs() % 97) / 97.0) * math.pi * 2.0;
  final tempoHz = 1.75 + ((trackSeed.abs() % 7) * 0.14);
  final kickPulse = 0.55 +
      0.45 * math.pow((math.sin(timeSec * math.pi * tempoHz) + 1) * 0.5, 2.2);

  for (var i = 0; i < barCount; i++) {
    final norm = barCount == 1 ? 0.0 : i / (barCount - 1);
    final bandProfile = norm < 0.28
        ? (0.95 - norm * 0.35)
        : (norm < 0.68
            ? (0.85 - (norm - 0.28) * 0.55)
            : (0.64 - (norm - 0.68) * 0.62));
    final bassBeat = norm < 0.32 ? kickPulse : (0.72 + 0.28 * kickPulse);
    final waveA =
        0.5 + 0.5 * math.sin(timeSec * (2.6 + i * 0.42) + seedPhase + i * 0.65);
    final waveB = 0.5 +
        0.5 *
            math.cos(timeSec * (5.1 + norm * 3.8) + seedPhase * 1.7 + i * 1.13);
    final energy =
        bandProfile * bassBeat * (0.28 + 0.48 * waveA + 0.24 * waveB);
    out[i] = (energy * (0.35 + 0.65 * gain)).clamp(0.04, 1.0);
  }
  return out;
}

/// Visualizador de espectro híbrido: FFT real en tiempo real vía Android `Visualizer(0)`
/// a hasta 60 Hz (R.S. Monitor sin límite de FPS) con respaldo sintético automático.
class MultimediaSpectrumWidget extends StatefulWidget {
  final bool isActive;
  final double volumePercent;
  final bool isAttenuated;
  final int trackSeed;
  final bool reduceGpuEffects;
  final bool cap30Fps;
  final bool realtimeEnabled;
  final Stream<dynamic>? realtimeStreamOverride;
  final Color primaryColor;
  final Color inkColor;
  final RsRetroPalette? retro;
  final bool isDark;
  final double height;

  const MultimediaSpectrumWidget({
    super.key,
    required this.isActive,
    required this.volumePercent,
    required this.isAttenuated,
    required this.trackSeed,
    required this.reduceGpuEffects,
    required this.cap30Fps,
    this.realtimeEnabled = false,
    this.realtimeStreamOverride,
    required this.primaryColor,
    required this.inkColor,
    required this.retro,
    required this.isDark,
    this.height = 40.0,
  });

  @override
  State<MultimediaSpectrumWidget> createState() =>
      _MultimediaSpectrumWidgetState();
}

class _MultimediaSpectrumWidgetState extends State<MultimediaSpectrumWidget>
    with SingleTickerProviderStateMixin {
  static const int _maxBars = 20;
  static const double _idleLevel = 0.03;
  static const int _liveSignalTimeoutMs = 1400;

  late final Ticker _ticker;
  late final ValueNotifier<int> _paintTick;
  final List<double> _levels = List<double>.filled(_maxBars, _idleLevel);
  final List<double> _peaks = List<double>.filled(_maxBars, _idleLevel);
  final List<double> _realtimeTargets = List<double>.filled(_maxBars, 0.0);

  StreamSubscription<dynamic>? _overrideSub;
  StreamSubscription<RealtimeSpectrumFrame>? _sharedBusSub;
  DateTime? _lastLiveSignalAt;
  Duration? _lastTickElapsed;
  Duration? _lastPaintElapsed;
  double _phaseSec = 0.0;

  @override
  void initState() {
    super.initState();
    _paintTick = ValueNotifier<int>(0);
    _ticker = createTicker(_onTick);
    _syncRealtimeSubscription();
    _syncTickerState();
  }

  @override
  void didUpdateWidget(covariant MultimediaSpectrumWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive ||
        oldWidget.realtimeEnabled != widget.realtimeEnabled ||
        oldWidget.realtimeStreamOverride != widget.realtimeStreamOverride) {
      if (oldWidget.realtimeStreamOverride != widget.realtimeStreamOverride) {
        _cancelRealtimeSubscription();
      }
      _syncRealtimeSubscription();
    }
    _syncTickerState();
  }

  void _syncRealtimeSubscription() {
    final shouldListen = widget.isActive &&
        (widget.realtimeEnabled || widget.realtimeStreamOverride != null);
    if (!shouldListen) {
      _cancelRealtimeSubscription();
      return;
    }
    if (widget.realtimeStreamOverride != null) {
      if (_overrideSub != null) return;
      _sharedBusSub?.cancel();
      _sharedBusSub = null;
      try {
        _overrideSub = widget.realtimeStreamOverride!.listen(
          _onRealtimeEvent,
          onError: (_) {
            _lastLiveSignalAt = null;
          },
          cancelOnError: false,
        );
      } catch (_) {
        _lastLiveSignalAt = null;
      }
      return;
    }

    if (_sharedBusSub != null) return;
    _overrideSub?.cancel();
    _overrideSub = null;
    _sharedBusSub = _SharedAudioSpectrumBus.instance.acquire(_applyFrame);
  }

  void _cancelRealtimeSubscription() {
    _overrideSub?.cancel();
    _overrideSub = null;
    _sharedBusSub?.cancel();
    _sharedBusSub = null;
    _lastLiveSignalAt = null;
  }

  void _onRealtimeEvent(dynamic event) {
    final frame = parseRealtimeSpectrumEvent(event, expectedBands: _maxBars);
    if (frame == null) return;
    _applyFrame(frame);
  }

  void _applyFrame(RealtimeSpectrumFrame frame) {
    for (var i = 0; i < _maxBars; i++) {
      _realtimeTargets[i] = frame.bands[i];
    }
    if (frame.hasLiveSignal) {
      _lastLiveSignalAt = DateTime.now();
    }
  }

  bool get _hasLiveFftSignal {
    if (!widget.realtimeEnabled && widget.realtimeStreamOverride == null) {
      return false;
    }
    final last = _lastLiveSignalAt;
    if (last == null) return false;
    return DateTime.now().difference(last).inMilliseconds <=
        _liveSignalTimeoutMs;
  }

  void _syncTickerState() {
    final needsDecay = !widget.isActive &&
        (_levels.any((v) => v > _idleLevel + 0.005) ||
            _peaks.any((v) => v > _idleLevel + 0.005));
    final shouldRun = widget.isActive || needsDecay;
    if (shouldRun && !_ticker.isActive) {
      _lastTickElapsed = null;
      _lastPaintElapsed = null;
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
      _lastTickElapsed = null;
      _lastPaintElapsed = null;
    }
  }

  void _onTick(Duration elapsed) {
    final dtSec = _lastTickElapsed == null
        ? (1.0 / 60.0)
        : ((elapsed - _lastTickElapsed!).inMicroseconds / 1000000.0)
            .clamp(0.001, 0.06);
    _lastTickElapsed = elapsed;

    // En R.S. Monitor siempre se refresca a máxima fluidez (60 Hz).
    // En RS Modern: 60 Hz por defecto, 45 Hz (~22 ms) cuando cap30Fps está activo.
    final isRetro = widget.retro != null;
    if (!isRetro &&
        widget.cap30Fps &&
        _lastPaintElapsed != null &&
        (elapsed - _lastPaintElapsed!).inMilliseconds < 22) {
      return;
    }
    _lastPaintElapsed = elapsed;

    final gain = widget.isActive
        ? (widget.volumePercent * (widget.isAttenuated ? 0.55 : 1.0))
            .clamp(0.0, 1.0)
        : 0.0;

    var allAtIdle = true;
    if (widget.isActive) {
      final useLiveFft = _hasLiveFftSignal;
      final List<double> targets;
      if (useLiveFft) {
        targets = _realtimeTargets;
      } else {
        _phaseSec += dtSec;
        targets = computeSpectrumBands(
          barCount: _maxBars,
          timeSec: _phaseSec,
          volumeGain: gain,
          trackSeed: widget.trackSeed,
        );
      }
      final attackRate = isRetro ? 28.0 : (useLiveFft ? 24.0 : 18.0);
      final decayRate = isRetro ? 12.5 : (useLiveFft ? 11.5 : 9.0);
      final peakFall = isRetro ? 0.58 : 0.48;
      for (var i = 0; i < _maxBars; i++) {
        final target = targets[i].clamp(_idleLevel, 1.0);
        final prev = _levels[i];
        final rate = target > prev ? attackRate : decayRate;
        final alpha = 1.0 - math.exp(-dtSec * rate);
        final next = prev + (target - prev) * alpha;
        _levels[i] = next;
        if (next >= _peaks[i]) {
          _peaks[i] = next;
        } else {
          _peaks[i] = math.max(_idleLevel, _peaks[i] - dtSec * peakFall);
        }
        allAtIdle = false;
      }
    } else {
      for (var i = 0; i < _maxBars; i++) {
        final next = _levels[i] +
            (_idleLevel - _levels[i]) * (1.0 - math.exp(-dtSec * 8.5));
        _levels[i] = next <= _idleLevel + 0.004 ? _idleLevel : next;
        _peaks[i] = math.max(_idleLevel, _peaks[i] - dtSec * 0.72);
        if (_levels[i] > _idleLevel + 0.004 || _peaks[i] > _idleLevel + 0.004) {
          allAtIdle = false;
        }
      }
    }

    _paintTick.value++;
    if (allAtIdle && !widget.isActive) {
      _ticker.stop();
      _lastTickElapsed = null;
      _lastPaintElapsed = null;
    }
  }

  @override
  void dispose() {
    _cancelRealtimeSubscription();
    _ticker.dispose();
    _paintTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 420;
        final barCount = (widget.retro != null || isCompact) ? 16 : 20;

        return RepaintBoundary(
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: ValueListenableBuilder<int>(
              valueListenable: _paintTick,
              builder: (_, __, ___) {
                return CustomPaint(
                  painter: _SpectrumPainter(
                    levels: _levels,
                    peaks: _peaks,
                    barCount: barCount,
                    primaryColor: widget.primaryColor,
                    inkColor: widget.inkColor,
                    retro: widget.retro,
                    isDark: widget.isDark,
                    reduceGpuEffects: widget.reduceGpuEffects,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _SpectrumPainter extends CustomPainter {
  final List<double> levels;
  final List<double> peaks;
  final int barCount;
  final Color primaryColor;
  final Color inkColor;
  final RsRetroPalette? retro;
  final bool isDark;
  final bool reduceGpuEffects;

  const _SpectrumPainter({
    required this.levels,
    required this.peaks,
    required this.barCount,
    required this.primaryColor,
    required this.inkColor,
    required this.retro,
    required this.isDark,
    required this.reduceGpuEffects,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || barCount <= 0) return;

    if (retro != null) {
      _paintRetroLcd(canvas, size, retro!);
    } else {
      _paintModernBars(canvas, size);
    }
  }

  void _paintRetroLcd(Canvas canvas, Size size, RsRetroPalette pal) {
    final rows = size.height >= 34 ? 12 : 8;
    const hGap = 3.0;
    const vGap = 1.5;
    final colW = (size.width - hGap * (barCount - 1)) / barCount;
    final cellH = (size.height - vGap * (rows - 1)) / rows;
    if (colW <= 0 || cellH <= 0) return;

    final inactivePaint = Paint()
      ..color = pal.line.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;
    final activePaint = Paint()
      ..color = pal.ink
      ..style = PaintingStyle.fill;
    final peakPaint = Paint()
      ..color = pal.accent
      ..style = PaintingStyle.fill;

    for (var i = 0; i < barCount; i++) {
      final sampleIdx = barCount <= 1
          ? 0
          : ((i * (levels.length - 1)) / (barCount - 1))
              .round()
              .clamp(0, levels.length - 1);
      final activeRows = (levels[sampleIdx] * rows).round().clamp(0, rows);
      final peakRow = ((peaks[sampleIdx] * rows).ceil() - 1).clamp(0, rows - 1);
      final x = i * (colW + hGap);

      for (var r = 0; r < rows; r++) {
        final y = size.height - ((r + 1) * cellH) - (r * vGap);
        final rect = Rect.fromLTWH(x, y, colW, cellH);
        if (r < activeRows) {
          canvas.drawRect(rect, activePaint);
        } else if (peaks[sampleIdx] > 0.05 && r == peakRow) {
          canvas.drawRect(rect, peakPaint);
        } else {
          canvas.drawRect(rect, inactivePaint);
        }
      }
    }
  }

  void _paintModernBars(Canvas canvas, Size size) {
    const hGap = 4.0;
    final barW = (size.width - hGap * (barCount - 1)) / barCount;
    if (barW <= 0) return;

    final shader = LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: <Color>[
        primaryColor,
        inkColor.withValues(alpha: isDark ? 0.92 : 0.84),
      ],
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final barPaint = Paint()..shader = shader;
    final peakPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;
    final trackPaint = Paint()
      ..color = inkColor.withValues(alpha: 0.10)
      ..style = PaintingStyle.fill;

    for (var i = 0; i < barCount; i++) {
      final sampleIdx = barCount <= 1
          ? 0
          : ((i * (levels.length - 1)) / (barCount - 1))
              .round()
              .clamp(0, levels.length - 1);
      final x = i * (barW + hGap);
      final bgRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, 0, barW, size.height),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      );
      canvas.drawRRect(bgRect, trackPaint);

      final levelH = (levels[sampleIdx].clamp(0.03, 1.0)) * size.height;
      final barRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, size.height - levelH, barW, levelH),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      );
      canvas.drawRRect(barRect, barPaint);

      if (peaks[sampleIdx] > 0.05) {
        final peakY =
            (size.height - (peaks[sampleIdx].clamp(0.0, 1.0) * size.height))
                .clamp(0.0, size.height - 2.0);
        canvas.drawRect(Rect.fromLTWH(x, peakY, barW, 2.0), peakPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpectrumPainter oldDelegate) => true;
}
