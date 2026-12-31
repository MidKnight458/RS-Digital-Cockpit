import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../providers/open_headunit_provider.dart';

/// Banner flotante de llamada entrante o activa (detectado vía notificaciones del sistema).
/// Permite contestar o colgar directamente desde Cockpit o R.S. Monitor.
class AaCallOverlayBanner extends ConsumerStatefulWidget {
  const AaCallOverlayBanner({super.key});

  @override
  ConsumerState<AaCallOverlayBanner> createState() =>
      _AaCallOverlayBannerState();
}

class _AaCallOverlayBannerState extends ConsumerState<AaCallOverlayBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ohu = ref.watch(openHeadunitProvider);
    final call = ohu.callState;
    final visible = call.active && !ohu.callBannerDismissed;

    if (visible && call.ringing) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else if (_pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0.0;
    }

    if (!visible) {
      return const SizedBox.shrink();
    }

    final retro = RsRetroPalette.maybeOf(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final greenColor = retro?.ink ?? RenaultSportPalette.shiftGreen(context);
    final redColor = retro?.accent ?? RenaultSportPalette.revLimiterRed;
    final accent = call.ringing ? greenColor : redColor;
    final bgColor = retro != null
        ? retro.panel
        : (isDark ? const Color(0xFF14201A) : const Color(0xFFECFDF5));
    final inkColor = retro?.ink ?? theme.colorScheme.onSurface;
    final mutedColor = retro?.muted ?? RenaultSportPalette.subtleText(context);
    final callerLabel = call.caller.isNotEmpty
        ? call.caller
        : (call.ringing
            ? l10n.pick('Llamada entrante', 'Incoming call')
            : l10n.pick('Llamada en curso', 'Active call'));
    final statusLabel = call.statusText.isNotEmpty
        ? call.statusText
        : (call.ringing
            ? l10n.pick('Entrante', 'Ringing')
            : l10n.pick('Conectada', 'Connected'));
    final notifier = ref.read(openHeadunitProvider.notifier);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        key: const ValueKey<String>('aa_call_overlay_banner'),
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(12),
          side: BorderSide(
            color: accent,
            width: retro != null ? 2.0 : 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              AnimatedBuilder(
                animation: _pulseController,
                builder: (_, __) {
                  final scale = call.ringing
                      ? (1.0 + _pulseController.value * 0.14)
                      : 1.0;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: retro != null
                            ? retro.inverseBg
                            : accent.withValues(alpha: 0.2),
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(18),
                        border: retro != null
                            ? Border.all(color: retro.ink, width: 1.4)
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        call.ringing
                            ? Icons.ring_volume_rounded
                            : Icons.phone_in_talk_rounded,
                        size: 20,
                        color: retro != null ? retro.inverseFg : accent,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      retro != null ? callerLabel.toUpperCase() : callerLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 13,
                              color: inkColor,
                            )
                          : TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: inkColor,
                            ),
                    ),
                    Text(
                      retro != null ? statusLabel.toUpperCase() : statusLabel,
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
              if (call.ringing) ...[
                const SizedBox(width: 6),
                ElevatedButton.icon(
                  key: const ValueKey<String>('aa_call_banner_answer'),
                  style: ElevatedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: retro != null
                        ? retro.inverseBg
                        : const Color(0xFF16A34A),
                    foregroundColor:
                        retro != null ? retro.inverseFg : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: retro != null
                          ? BorderRadius.zero
                          : BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  onPressed: () {
                    TactileSoundHook.playTap();
                    notifier.answerCall();
                  },
                  icon: const Icon(Icons.call_rounded, size: 16),
                  label: Text(
                    l10n.pick('CONTESTAR', 'ANSWER'),
                    style: retro != null
                        ? AppTheme.rsMatrixStyle(
                            fontSize: 10.5,
                            color: retro.inverseFg,
                          )
                        : const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              ElevatedButton.icon(
                key: const ValueKey<String>('aa_call_banner_end'),
                style: ElevatedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor:
                      retro != null ? retro.bg : const Color(0xFFDC2626),
                  foregroundColor: retro != null ? retro.accent : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: retro != null
                        ? BorderRadius.zero
                        : BorderRadius.circular(8),
                    side: retro != null
                        ? BorderSide(color: retro.accent, width: 1.4)
                        : BorderSide.none,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
                onPressed: () {
                  TactileSoundHook.playTap();
                  notifier.endCall();
                },
                icon: const Icon(Icons.call_end_rounded, size: 16),
                label: Text(
                  l10n.pick('COLGAR', 'END'),
                  style: retro != null
                      ? AppTheme.rsMatrixStyle(
                          fontSize: 10.5,
                          color: retro.accent,
                        )
                      : const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                ),
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: l10n.pick('Ocultar', 'Dismiss'),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                onPressed: () {
                  TactileSoundHook.playTap();
                  notifier.dismissCallBanner();
                },
                icon: Icon(Icons.close_rounded, size: 17, color: mutedColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
