import 'dart:async';
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/launcher/car_launcher_service.dart';
import '../../core/theme/app_theme.dart';
import '../cockpit_dashboard/widgets/cabin_apps_drawer_sheet.dart';
import '../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../rs_monitor/services/tactile_sound_service.dart';
import '../settings/models/app_settings_models.dart';
import '../settings/providers/app_settings_provider.dart';
import 'multimedia_spectrum_widget.dart';
import 'speed_auto_volume_provider.dart';

enum MediaRepeatMode { off, all, one }

class MultimediaHubState {
  final bool hasMediaPermission;
  final bool hasActiveSession;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final int positionMs;
  final bool isPlaying;
  final String sourcePackage;
  final String sourceAppName;
  final Uint8List? albumArtBytes;
  final String? albumArtUri;
  final String artworkKey;
  final bool hasAudioVisualizerPermission;
  final bool audioVisualizerSupported;
  final bool audioVisualizerChecked;
  final bool shuffleEnabled;
  final MediaRepeatMode repeatMode;

  // Volumen físico y Atenuación (ATT -75%)
  final double volumePercent;
  final int currentStep;
  final int maxStep;
  final bool isMuted;
  final bool isAttenuated;
  final double? preAttVolumePercent;
  final bool isVolumeFixed;
  final bool isHeadUnitVolume;

  const MultimediaHubState({
    this.hasMediaPermission = false,
    this.hasActiveSession = false,
    this.title = 'Reproductor en espera',
    this.artist = 'Reproduce música en tu dispositivo',
    this.album = '',
    this.durationMs = 0,
    this.positionMs = 0,
    this.isPlaying = false,
    this.sourcePackage = 'com.spotify.music',
    this.sourceAppName = 'Reproductor del Sistema',
    this.albumArtBytes,
    this.albumArtUri,
    this.artworkKey = '',
    this.hasAudioVisualizerPermission = false,
    this.audioVisualizerSupported = false,
    this.audioVisualizerChecked = false,
    this.shuffleEnabled = false,
    this.repeatMode = MediaRepeatMode.off,
    this.volumePercent = 0.65,
    this.currentStep = 10,
    this.maxStep = 15,
    this.isMuted = false,
    this.isAttenuated = false,
    this.preAttVolumePercent,
    this.isVolumeFixed = false,
    this.isHeadUnitVolume = false,
  });

  double get progressRatio {
    if (durationMs <= 0) return 0.0;
    return (positionMs / durationMs).clamp(0.0, 1.0);
  }

  bool get hasArtwork =>
      albumArtBytes != null ||
      (albumArtUri != null &&
          (albumArtUri!.startsWith('http://') ||
              albumArtUri!.startsWith('https://')));

  MultimediaHubState copyWith({
    bool? hasMediaPermission,
    bool? hasActiveSession,
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    int? positionMs,
    bool? isPlaying,
    String? sourcePackage,
    String? sourceAppName,
    Uint8List? albumArtBytes,
    bool clearAlbumArt = false,
    String? albumArtUri,
    bool clearAlbumArtUri = false,
    String? artworkKey,
    bool? hasAudioVisualizerPermission,
    bool? audioVisualizerSupported,
    bool? audioVisualizerChecked,
    bool? shuffleEnabled,
    MediaRepeatMode? repeatMode,
    double? volumePercent,
    int? currentStep,
    int? maxStep,
    bool? isMuted,
    bool? isAttenuated,
    double? preAttVolumePercent,
    bool? isVolumeFixed,
    bool? isHeadUnitVolume,
  }) {
    return MultimediaHubState(
      hasMediaPermission: hasMediaPermission ?? this.hasMediaPermission,
      hasActiveSession: hasActiveSession ?? this.hasActiveSession,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      positionMs: positionMs ?? this.positionMs,
      isPlaying: isPlaying ?? this.isPlaying,
      sourcePackage: sourcePackage ?? this.sourcePackage,
      sourceAppName: sourceAppName ?? this.sourceAppName,
      albumArtBytes:
          clearAlbumArt ? null : (albumArtBytes ?? this.albumArtBytes),
      albumArtUri: clearAlbumArtUri ? null : (albumArtUri ?? this.albumArtUri),
      artworkKey: artworkKey ?? this.artworkKey,
      hasAudioVisualizerPermission:
          hasAudioVisualizerPermission ?? this.hasAudioVisualizerPermission,
      audioVisualizerSupported:
          audioVisualizerSupported ?? this.audioVisualizerSupported,
      audioVisualizerChecked:
          audioVisualizerChecked ?? this.audioVisualizerChecked,
      shuffleEnabled: shuffleEnabled ?? this.shuffleEnabled,
      repeatMode: repeatMode ?? this.repeatMode,
      volumePercent: volumePercent ?? this.volumePercent,
      currentStep: currentStep ?? this.currentStep,
      maxStep: maxStep ?? this.maxStep,
      isMuted: isMuted ?? this.isMuted,
      isAttenuated: isAttenuated ?? this.isAttenuated,
      preAttVolumePercent: preAttVolumePercent ?? this.preAttVolumePercent,
      isVolumeFixed: isVolumeFixed ?? this.isVolumeFixed,
      isHeadUnitVolume: isHeadUnitVolume ?? this.isHeadUnitVolume,
    );
  }
}

class MultimediaHubNotifier extends Notifier<MultimediaHubState> {
  static const MethodChannel _channel =
      MethodChannel('com.renaultsport.clio172/launcher');

  Timer? _sessionPollTimer;
  bool _isVisibleActive = false;
  bool _performanceMode = false;

  @override
  MultimediaHubState build() {
    _performanceMode = ref.read(appSettingsProvider).performanceMode;
    _updatePollingForVisibility(_computeVisibilityActive());

    ref.listen<CockpitSectionTab>(cockpitTabProvider, (_, __) {
      _updatePollingForVisibility(_computeVisibilityActive());
    });
    ref.listen<AppSettingsState>(appSettingsProvider, (_, next) {
      final perfChanged = _performanceMode != next.performanceMode;
      _performanceMode = next.performanceMode;
      final shouldPoll = _computeVisibilityActive();
      if (perfChanged && shouldPoll && _isVisibleActive) {
        _restartPollTimer();
      } else {
        _updatePollingForVisibility(shouldPoll);
      }
    });

    ref.onDispose(() {
      _sessionPollTimer?.cancel();
      _sessionPollTimer = null;
    });

    return MultimediaHubState(
      title: AppL10n.pickSystem('Reproductor en espera', 'Player on standby'),
      artist: AppL10n.pickSystem(
        'Reproduce música en tu dispositivo',
        'Play music on your device',
      ),
      sourceAppName: AppL10n.pickSystem(
        'Reproductor del Sistema',
        'System Player',
      ),
    );
  }

  bool _computeVisibilityActive() {
    final activeTab = ref.read(cockpitTabProvider);
    if (activeTab == CockpitSectionTab.multimediaHub) return true;
    if (activeTab == CockpitSectionTab.cockpitHud) {
      return ref
          .read(appSettingsProvider)
          .cockpitLayout
          .containsCard(CockpitCardType.mediaControl);
    }
    return false;
  }

  void _updatePollingForVisibility(bool visible) {
    if (visible == _isVisibleActive) return;
    _isVisibleActive = visible;
    if (visible) {
      _pollSystemMediaSession();
      refreshAudioVisualizerStatus();
      _restartPollTimer();
    } else {
      _sessionPollTimer?.cancel();
      _sessionPollTimer = null;
    }
  }

  Future<void> refreshAudioVisualizerStatus() async {
    try {
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('getAudioVisualizerStatus');
      if (raw == null) return;
      state = state.copyWith(
        hasAudioVisualizerPermission: (raw['hasPermission'] as bool?) ?? false,
        audioVisualizerSupported: (raw['supported'] as bool?) ?? false,
        audioVisualizerChecked: true,
      );
    } catch (_) {}
  }

  Future<bool> requestAudioVisualizerPermission() async {
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestAudioVisualizerPermission');
      final ok = granted ?? false;
      state = state.copyWith(
        hasAudioVisualizerPermission: ok,
        audioVisualizerChecked: true,
      );
      return ok;
    } catch (_) {
      return false;
    }
  }

  void _restartPollTimer() {
    _sessionPollTimer?.cancel();
    _sessionPollTimer = Timer.periodic(
      Duration(milliseconds: _performanceMode ? 1000 : 700),
      (_) => _pollSystemMediaSession(),
    );
  }

  Future<void> _pollSystemMediaSession() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getSystemMediaSession',
        <String, dynamic>{'lastArtworkKey': state.artworkKey},
      );
      if (raw == null) return;
      _applyMediaSessionMap(raw);
    } catch (_) {}
  }

  @visibleForTesting
  void applyMediaSessionMapForTest(Map<dynamic, dynamic> raw) =>
      _applyMediaSessionMap(raw);

  void _applyMediaSessionMap(Map<dynamic, dynamic> raw) {
    final hasPerm = (raw['hasPermission'] as bool?) ?? state.hasMediaPermission;
    final hasActive =
        (raw['hasActiveSession'] as bool?) ?? state.hasActiveSession;
    final title = (raw['title'] as String?) ?? state.title;
    final artist = (raw['artist'] as String?) ?? state.artist;
    final album = (raw['album'] as String?) ?? state.album;
    final durationMs = (raw['durationMs'] as num?)?.toInt() ?? 0;
    final positionMs = (raw['positionMs'] as num?)?.toInt() ?? 0;
    final isPlaying = (raw['isPlaying'] as bool?) ?? false;
    final sourcePkg = (raw['sourcePackage'] as String?) ?? state.sourcePackage;
    final sourceName = (raw['sourceAppName'] as String?) ?? state.sourceAppName;
    final artworkKey = (raw['artworkKey'] as String?) ?? state.artworkKey;
    final artworkUnchanged = (raw['artworkUnchanged'] as bool?) ?? false;
    final artBytes = artworkUnchanged
        ? state.albumArtBytes
        : raw['albumArtBytes'] as Uint8List?;
    final artUri = artworkUnchanged
        ? ((raw['albumArtUri'] as String?) ?? state.albumArtUri)
        : raw['albumArtUri'] as String?;

    var currentStep = state.currentStep;
    var maxStep = state.maxStep;
    var volumePercent = state.volumePercent;
    var isMuted = state.isMuted;
    var isVolumeFixed = state.isVolumeFixed;
    var isHeadUnitVolume = state.isHeadUnitVolume;

    final volMap = raw['volume'] as Map<dynamic, dynamic>?;
    if (volMap != null) {
      currentStep = (volMap['current'] as num?)?.toInt() ?? currentStep;
      maxStep = (volMap['max'] as num?)?.toInt() ?? maxStep;
      volumePercent = ((volMap['percent'] as num?)?.toDouble() ?? volumePercent)
          .clamp(0.0, 1.0);
      isMuted = (volMap['isMuted'] as bool?) ?? isMuted;
      isVolumeFixed = (volMap['isVolumeFixed'] as bool?) ?? isVolumeFixed;
      isHeadUnitVolume = (volMap['isHeadUnit'] as bool?) ?? isHeadUnitVolume;
    }

    state = state.copyWith(
      hasMediaPermission: hasPerm,
      hasActiveSession: hasActive,
      title: title,
      artist: artist,
      album: album,
      durationMs: durationMs,
      positionMs: positionMs,
      isPlaying: isPlaying,
      sourcePackage: sourcePkg,
      sourceAppName: sourceName,
      artworkKey: artworkKey,
      albumArtBytes: artBytes,
      clearAlbumArt: !artworkUnchanged && artBytes == null,
      albumArtUri: artUri,
      clearAlbumArtUri: !artworkUnchanged && artUri == null,
      currentStep: currentStep,
      maxStep: maxStep,
      volumePercent: volumePercent,
      isMuted: isMuted,
      isVolumeFixed: isVolumeFixed,
      isHeadUnitVolume: isHeadUnitVolume,
    );
  }

  Future<void> openMediaPermissionSettings() async {
    try {
      await _channel.invokeMethod<bool>('openMediaListenerSettings');
    } catch (_) {}
  }

  Future<void> openActivePlayerApp() async {
    HapticFeedback.lightImpact();
    try {
      await _channel.invokeMethod<bool>(
        'launchExternalApp',
        <String, dynamic>{
          'packageName': state.sourcePackage,
          'fallbackUrl': 'https://open.spotify.com',
        },
      );
    } catch (_) {}
  }

  Future<void> sendMediaTransportCommand(String command) async {
    HapticFeedback.lightImpact();
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'sendMediaKey',
        <String, dynamic>{'command': command},
      );
      if (raw != null) {
        _applyMediaSessionMap(raw);
      }
      await Future<void>.delayed(const Duration(milliseconds: 220));
      await _pollSystemMediaSession();
    } catch (_) {}
  }

  Future<void> toggleShuffle() async {
    HapticFeedback.selectionClick();
    final nextVal = !state.shuffleEnabled;
    state = state.copyWith(shuffleEnabled: nextVal);
    try {
      await _channel.invokeMethod<bool>(
        'toggleShuffle',
        <String, dynamic>{'enabled': nextVal},
      );
    } catch (_) {}
  }

  Future<void> cycleRepeatMode() async {
    HapticFeedback.selectionClick();
    final nextMode = switch (state.repeatMode) {
      MediaRepeatMode.off => MediaRepeatMode.all,
      MediaRepeatMode.all => MediaRepeatMode.one,
      MediaRepeatMode.one => MediaRepeatMode.off,
    };
    state = state.copyWith(repeatMode: nextMode);
    final androidRepeatInt = switch (nextMode) {
      MediaRepeatMode.off => 0,
      MediaRepeatMode.one => 1,
      MediaRepeatMode.all => 2,
    };
    try {
      await _channel.invokeMethod<bool>(
        'toggleRepeat',
        <String, dynamic>{'mode': androidRepeatInt},
      );
    } catch (_) {}
  }

  Future<void> seekToRatio(double ratio) async {
    if (state.durationMs <= 0) return;
    final targetMs = (ratio.clamp(0.0, 1.0) * state.durationMs).round();
    state = state.copyWith(positionMs: targetMs);
    try {
      await _channel.invokeMethod<bool>(
        'seekMediaTo',
        <String, dynamic>{'positionMs': targetMs},
      );
    } catch (_) {}
  }

  String get _currentVolumeModeValue =>
      ref.read(appSettingsProvider).volumeControlMode.channelValue;

  Future<void> openSystemVolumePanel() async {
    HapticFeedback.lightImpact();
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'openSystemVolumePanel',
      );
      if (raw != null) {
        final current = (raw['current'] as num?)?.toInt() ?? state.currentStep;
        final max = (raw['max'] as num?)?.toInt() ?? state.maxStep;
        final pct = (raw['percent'] as num?)?.toDouble() ?? state.volumePercent;
        final isFixed = (raw['isVolumeFixed'] as bool?) ?? state.isVolumeFixed;
        final isHu = (raw['isHeadUnit'] as bool?) ?? state.isHeadUnitVolume;
        state = state.copyWith(
          currentStep: current,
          maxStep: max,
          volumePercent: pct.clamp(0.0, 1.0),
          isVolumeFixed: isFixed,
          isHeadUnitVolume: isHu,
        );
      }
    } catch (_) {}
  }

  Future<double> readWindowBrightness() async {
    try {
      final raw = await _channel.invokeMethod<num>('getWindowBrightness');
      if (raw != null && raw.isFinite) {
        return raw.toDouble().clamp(0.06, 1.0);
      }
    } catch (_) {}
    return 0.7;
  }

  Future<double> setWindowBrightness(double level) async {
    final clamped = level.clamp(0.06, 1.0);
    try {
      final raw = await _channel.invokeMethod<num>(
        'setWindowBrightness',
        <String, dynamic>{'level': clamped},
      );
      if (raw != null && raw.isFinite) {
        return raw.toDouble().clamp(0.06, 1.0);
      }
    } catch (_) {}
    return clamped;
  }

  /// Ajuste automático GALA sin hápticos ni sobrescribir la preferencia manual base.
  Future<void> applyAutoVolumeDelta(int delta) async {
    if (delta == 0) return;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'adjustVolumeStep',
        <String, dynamic>{
          'delta': delta,
          'toggleMute': false,
          'volumeMode': _currentVolumeModeValue,
        },
      );
      if (raw != null) {
        final current = (raw['current'] as num?)?.toInt() ?? state.currentStep;
        final max = (raw['max'] as num?)?.toInt() ?? state.maxStep;
        final pct = (raw['percent'] as num?)?.toDouble() ?? state.volumePercent;
        final isFixed = (raw['isVolumeFixed'] as bool?) ?? state.isVolumeFixed;
        final isHu = (raw['isHeadUnit'] as bool?) ?? state.isHeadUnitVolume;
        final isMuted = (raw['isMuted'] as bool?) ?? state.isMuted;
        state = state.copyWith(
          currentStep: current,
          maxStep: max,
          volumePercent: pct.clamp(0.0, 1.0),
          isMuted: isMuted,
          isVolumeFixed: isFixed,
          isHeadUnitVolume: isHu,
        );
      }
    } catch (_) {}
  }

  /// Ajusta el volumen multimedia de forma adaptativa según el tipo de dispositivo.
  Future<void> setTabletVolume(double nextPercent) async {
    final clamped = nextPercent.clamp(0.0, 1.0);
    final nextStep = (clamped * state.maxStep).round();
    state = state.copyWith(
      volumePercent: clamped,
      currentStep: nextStep,
      isMuted: clamped == 0.0,
      isAttenuated: false,
    );
    ref
        .read(speedAutoVolumeProvider.notifier)
        .notifyManualVolumeChange(nextStep, state.maxStep);
    try {
      await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'setVolume',
        <String, dynamic>{
          'percent': clamped,
          'volumeMode': _currentVolumeModeValue,
        },
      );
    } catch (_) {}
  }

  Future<void> adjustVolumeStep(int delta) async {
    HapticFeedback.selectionClick();
    state = state.copyWith(isAttenuated: false);
    final fallbackStep = (state.currentStep + delta)
        .clamp(0, state.maxStep > 0 ? state.maxStep : 15);
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'adjustVolumeStep',
        <String, dynamic>{
          'delta': delta,
          'toggleMute': false,
          'volumeMode': _currentVolumeModeValue,
        },
      );
      if (raw != null) {
        final current = (raw['current'] as num?)?.toInt() ?? fallbackStep;
        final max = (raw['max'] as num?)?.toInt() ?? state.maxStep;
        final pct = (raw['percent'] as num?)?.toDouble() ?? state.volumePercent;
        final isFixed = (raw['isVolumeFixed'] as bool?) ?? state.isVolumeFixed;
        final isHu = (raw['isHeadUnit'] as bool?) ?? state.isHeadUnitVolume;
        state = state.copyWith(
          currentStep: current,
          maxStep: max,
          volumePercent: pct.clamp(0.0, 1.0),
          isVolumeFixed: isFixed,
          isHeadUnitVolume: isHu,
        );
      } else {
        final max = state.maxStep > 0 ? state.maxStep : 15;
        state = state.copyWith(
          currentStep: fallbackStep,
          volumePercent: (fallbackStep / max).clamp(0.0, 1.0),
        );
      }
      ref
          .read(speedAutoVolumeProvider.notifier)
          .notifyManualVolumeChange(state.currentStep, state.maxStep);
    } catch (_) {
      ref
          .read(speedAutoVolumeProvider.notifier)
          .notifyManualVolumeChange(state.currentStep, state.maxStep);
    }
  }

  /// Botón **ATT** al lado izquierdo:
  /// - 1er toque: atenúa el volumen actual sin subirlo nunca si ya estaba bajo.
  /// - 2do toque: regresa el volumen exactamente a donde estaba antes de tocar ATT.
  Future<void> toggleAttenuation() async {
    HapticFeedback.mediumImpact();
    if (!state.isAttenuated) {
      var currentStep = state.currentStep;
      var maxStep = state.maxStep > 0 ? state.maxStep : 15;
      var originalVol = state.volumePercent;

      try {
        final volMap = await _channel
            .invokeMethod<Map<dynamic, dynamic>>('getVolumeState');
        if (volMap != null) {
          currentStep = (volMap['current'] as num?)?.toInt() ?? currentStep;
          maxStep = (volMap['max'] as num?)?.toInt() ?? maxStep;
          originalVol = ((volMap['percent'] as num?)?.toDouble() ?? originalVol)
              .clamp(0.0, 1.0);
        }
      } catch (_) {}

      final int targetStep;
      if (currentStep <= 0) {
        targetStep = 0;
      } else {
        targetStep = (currentStep * 0.25).round().clamp(0, currentStep - 1);
      }

      final attenuatedVol =
          maxStep > 0 ? (targetStep / maxStep).clamp(0.0, originalVol) : 0.0;

      state = state.copyWith(
        preAttVolumePercent: originalVol,
        isAttenuated: true,
        volumePercent: attenuatedVol,
        currentStep: targetStep,
        maxStep: maxStep,
        isMuted: targetStep == 0,
      );
      ref
          .read(speedAutoVolumeProvider.notifier)
          .notifyManualVolumeChange(targetStep, maxStep);
      try {
        await _channel.invokeMethod<Map<dynamic, dynamic>>(
          'setVolume',
          <String, dynamic>{
            'percent': attenuatedVol,
            'volumeMode': _currentVolumeModeValue,
          },
        );
      } catch (_) {}
    } else {
      final restoredVol =
          (state.preAttVolumePercent ?? state.volumePercent).clamp(0.0, 1.0);
      final maxStep = state.maxStep > 0 ? state.maxStep : 15;
      final restoredStep = (restoredVol * maxStep).round().clamp(0, maxStep);
      state = state.copyWith(
        isAttenuated: false,
        volumePercent: restoredVol,
        currentStep: restoredStep,
        isMuted: restoredStep == 0,
      );
      ref
          .read(speedAutoVolumeProvider.notifier)
          .notifyManualVolumeChange(restoredStep, maxStep);
      try {
        await _channel.invokeMethod<Map<dynamic, dynamic>>(
          'setVolume',
          <String, dynamic>{
            'percent': restoredVol,
            'volumeMode': _currentVolumeModeValue,
          },
        );
      } catch (_) {}
    }
  }
}

final multimediaHubProvider =
    NotifierProvider<MultimediaHubNotifier, MultimediaHubState>(
  MultimediaHubNotifier.new,
);

/// Menú **MULTIMEDIA** rediseñado:
/// - Tarjeta principal con el arte de la canción a fondo completo + filtro translúcido adaptable al tema activo (Claro / Oscuro / Auto).
/// - Interfaz limpia y centrada con botones Random (Shuffle), Anterior, Play/Pausa, Siguiente y Repeat.
/// - Barra de volumen inferior con botón **ATT** al lado izquierdo y slider silencioso (sin popup Android).
class MultimediaHubScreen extends ConsumerStatefulWidget {
  const MultimediaHubScreen({super.key});

  @override
  ConsumerState<MultimediaHubScreen> createState() =>
      _MultimediaHubScreenState();
}

class _MultimediaHubScreenState extends ConsumerState<MultimediaHubScreen> {
  String? _requestedIconForKey;

  Future<void> _openDspPicker(MultimediaDspShortcutConfig dspShortcut) async {
    final l10n = context.l10n;
    final picked = await showInstalledAppPickerSheet(
      context,
      title: l10n.pick('BOTÓN RÁPIDO DSP / APP', 'QUICK DSP / APP BUTTON'),
      currentAppKey: dspShortcut.isConfigured ? dspShortcut.appKey : null,
      allowClear: dspShortcut.isConfigured,
      prioritizeAudioApps: true,
    );
    if (picked == null || !mounted) return;
    final settingsNotifier = ref.read(appSettingsProvider.notifier);
    if (picked.cleared) {
      await settingsNotifier.clearMultimediaDspShortcutApp();
    } else if (picked.app != null) {
      final app = picked.app!;
      await settingsNotifier.setMultimediaDspShortcutApp(
        packageName: app.packageName,
        activityName: app.activityName,
        appLabel: app.label,
      );
    }
  }

  Future<void> _onTapDspButton(MultimediaDspShortcutConfig dspShortcut) async {
    TactileSoundHook.playTap();
    if (!dspShortcut.isConfigured) {
      await _openDspPicker(dspShortcut);
      return;
    }
    unawaited(
      ref.read(cabinLauncherProvider.notifier).recordRecentLaunch(
            dspShortcut.appKey,
          ),
    );
    await ref.read(carLauncherServiceProvider).launchPackage(
          dspShortcut.packageName!,
          activityName: dspShortcut.activityName,
        );
  }

  Future<void> _onLongPressDspButton(
    MultimediaDspShortcutConfig dspShortcut,
  ) async {
    HapticFeedback.mediumImpact();
    TactileSoundHook.playTap();
    await _openDspPicker(dspShortcut);
  }

  @override
  Widget build(BuildContext context) {
    final mediaState = ref.watch(multimediaHubProvider);
    final mediaNotifier = ref.read(multimediaHubProvider.notifier);
    final reduceGpuEffects = ref.watch(
      appSettingsProvider.select((s) => s.effectiveDisableHeavyEffects),
    );
    final volumeMode = ref.watch(
      appSettingsProvider.select((s) => s.volumeControlMode),
    );
    final showVolumeBar = ref.watch(
      appSettingsProvider.select((s) => s.showMultimediaVolumeBar),
    );
    final gesturesEnabled = ref.watch(
      appSettingsProvider.select((s) => s.multimediaGesturesEnabled),
    );
    final visualizerEnabled = ref.watch(
      appSettingsProvider.select((s) => s.multimediaVisualizerEnabled),
    );
    final dspShortcut = ref.watch(
      appSettingsProvider.select((s) => s.multimediaDspShortcut),
    );
    final dspInstalledApp = dspShortcut.isConfigured
        ? ref.watch(
            cabinLauncherProvider.select(
              (s) => s.findInstalledByKey(dspShortcut.appKey),
            ),
          )
        : null;
    if (dspShortcut.isConfigured &&
        dspInstalledApp == null &&
        _requestedIconForKey != dspShortcut.appKey) {
      _requestedIconForKey = dspShortcut.appKey;
      Future.microtask(
        () => ref.read(cabinLauncherProvider.notifier).loadInstalledApps(),
      );
    }
    final cap30Fps = ref.watch(
      appSettingsProvider.select((s) => s.effective30FpsCap),
    );
    final galaState = ref.watch(speedAutoVolumeProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _FullArtworkCenteredPlayerCard(
            state: mediaState,
            notifier: mediaNotifier,
            reduceGpuEffects: reduceGpuEffects,
            cap30Fps: cap30Fps,
            gesturesEnabled: gesturesEnabled,
            visualizerEnabled: visualizerEnabled,
            galaState: galaState,
            dspShortcut: dspShortcut,
            dspInstalledApp: dspInstalledApp,
            onTapDspShortcut: () => _onTapDspButton(dspShortcut),
            onLongPressDspShortcut: () => _onLongPressDspButton(dspShortcut),
          ),
        ),
        if (showVolumeBar) ...[
          const SizedBox(height: 8),
          _VolumeBarWithLeftAtt(
            state: mediaState,
            notifier: mediaNotifier,
            reduceGpuEffects: reduceGpuEffects,
            volumeMode: volumeMode,
          ),
        ],
      ],
    );
  }
}

class _FullArtworkCenteredPlayerCard extends StatefulWidget {
  final MultimediaHubState state;
  final MultimediaHubNotifier notifier;
  final bool reduceGpuEffects;
  final bool cap30Fps;
  final bool gesturesEnabled;
  final bool visualizerEnabled;
  final SpeedAutoVolumeLiveState galaState;
  final MultimediaDspShortcutConfig dspShortcut;
  final InstalledCabinApp? dspInstalledApp;
  final VoidCallback onTapDspShortcut;
  final VoidCallback onLongPressDspShortcut;

  const _FullArtworkCenteredPlayerCard({
    required this.state,
    required this.notifier,
    required this.reduceGpuEffects,
    required this.cap30Fps,
    required this.gesturesEnabled,
    required this.visualizerEnabled,
    required this.galaState,
    required this.dspShortcut,
    required this.dspInstalledApp,
    required this.onTapDspShortcut,
    required this.onLongPressDspShortcut,
  });

  static String _formatMs(int ms) {
    final totalSeconds = (ms ~/ 1000).clamp(0, 35999);
    final minutes = totalSeconds ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  State<_FullArtworkCenteredPlayerCard> createState() =>
      _FullArtworkCenteredPlayerCardState();
}

class _FullArtworkCenteredPlayerCardState
    extends State<_FullArtworkCenteredPlayerCard> {
  String? _hudLabel;
  IconData? _hudIcon;
  double? _hudProgress;
  bool _hudVisible = false;
  Timer? _hudHideTimer;

  double _horizDragAccum = 0.0;
  bool _vertIsBrightness = false;
  double _brightnessLevel = 0.7;
  double _vertVolAccum = 0.0;
  bool _vertDidAdjust = false;
  int _brightnessDragGen = 0;

  @override
  void dispose() {
    _hudHideTimer?.cancel();
    _hudHideTimer = null;
    super.dispose();
  }

  void _showHud({
    required String label,
    required IconData icon,
    double? progress,
  }) {
    _hudHideTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _hudLabel = label;
      _hudIcon = icon;
      _hudProgress = progress;
      _hudVisible = true;
    });
    _hudHideTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() => _hudVisible = false);
      }
    });
  }

  void _handleDoubleTapPlayPause() {
    if (!widget.gesturesEnabled) return;
    final state = widget.state;
    final l10n = context.l10n;
    TactileSoundHook.playTap();
    unawaited(
      widget.notifier.sendMediaTransportCommand('play_pause'),
    );
    _showHud(
      label: state.isPlaying ? l10n.pick('PAUSA', 'PAUSE') : 'PLAY',
      icon: state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final notifier = widget.notifier;
    final reduceGpuEffects = widget.reduceGpuEffects;
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context);
    final primary = retro?.accent ?? Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inkColor = retro?.ink ??
        (isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A));
    final mutedInkColor = retro?.muted ??
        (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, cardConstraints) {
          final maxW = cardConstraints.maxWidth;
          final maxH = cardConstraints.maxHeight;
          final isNarrow = maxW < 460;
          final scale = (maxH / 430.0).clamp(0.54, 1.15);
          final padH = isNarrow ? 14.0 : 26.0;
          final padV = (12.0 * scale).clamp(6.0, 18.0);
          final contentW = (maxW - padH * 2).clamp(240.0, 780.0);
          final titleSize = (28.0 * scale).clamp(17.0, 32.0);
          final artistSize = (14.5 * scale).clamp(11.0, 16.5);
          final gapLg = (14.0 * scale).clamp(5.0, 20.0);
          final gapSm = (8.0 * scale).clamp(4.0, 12.0);
          final playSize = (96.0 * scale).clamp(54.0, 108.0);
          final skipSize = (74.0 * scale).clamp(42.0, 82.0);
          final auxSize = (60.0 * scale).clamp(36.0, 68.0);
          final specHeight = (42.0 * scale).clamp(22.0, 50.0);

          final stackBody = Stack(
            fit: StackFit.expand,
            children: [
              // 1. Fondo completo con el arte de la canción
              if (state.albumArtBytes != null)
                Image.memory(
                  state.albumArtBytes!,
                  cacheWidth: 384,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                )
              else if (state.albumArtUri != null &&
                  (state.albumArtUri!.startsWith('http://') ||
                      state.albumArtUri!.startsWith('https://')))
                CachedNetworkImage(
                  imageUrl: state.albumArtUri!,
                  memCacheWidth: 384,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => _FallbackBackdrop(
                    primary: primary,
                    isDark: isDark,
                    retro: retro,
                  ),
                )
              else
                _FallbackBackdrop(
                  primary: primary,
                  isDark: isDark,
                  retro: retro,
                ),

              // 2. Filtro translúcido adaptable al tema (sin BackdropFilter en Modo Rendimiento / Retro)
              _buildScrimLayer(isDark, retro, reduceGpuEffects),

              if (widget.gesturesEnabled)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: _handleDoubleTapPlayPause,
                  ),
                ),

              // 3. Interfaz Centrada de Metadatos, Espectro, Progreso y Controles (sin scroll; todo cabe en pantalla)
              Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: padH,
                    vertical: padV,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: contentW,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Fuente activa + badge GALA + botón de permiso si aún no se habilita
                          Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              InkWell(
                                onTap: notifier.openActivePlayerApp,
                                borderRadius: retro != null
                                    ? BorderRadius.zero
                                    : BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: retro != null
                                        ? retro.panel
                                        : (isDark
                                            ? const Color(0xFF1C2026)
                                                .withValues(alpha: 0.74)
                                            : Colors.white
                                                .withValues(alpha: 0.72)),
                                    borderRadius: retro != null
                                        ? BorderRadius.zero
                                        : BorderRadius.circular(20),
                                    border: Border.all(
                                      color: retro != null
                                          ? retro.ink
                                          : inkColor.withValues(alpha: 0.16),
                                      width: retro != null ? 1.5 : 1.0,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.graphic_eq_rounded,
                                        size: 17,
                                        color: retro?.ink ?? primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        state.sourceAppName.toUpperCase(),
                                        style: retro != null
                                            ? AppTheme.rsMatrixStyle(
                                                fontSize: 11.5,
                                                color: retro.ink,
                                              )
                                            : AppTheme.telemetryNumericStyle(
                                                fontSize: 11.5,
                                                color: inkColor,
                                              ),
                                      ),
                                      const SizedBox(width: 5),
                                      Icon(
                                        Icons.open_in_new_rounded,
                                        size: 13.5,
                                        color: mutedInkColor,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (widget.dspShortcut.visible)
                                _MultimediaDspShortcutPill(
                                  shortcut: widget.dspShortcut,
                                  installedApp: widget.dspInstalledApp,
                                  retro: retro,
                                  primary: primary,
                                  inkColor: inkColor,
                                  isDark: isDark,
                                  onTap: widget.onTapDspShortcut,
                                  onLongPress: widget.onLongPressDspShortcut,
                                ),
                              if (widget.visualizerEnabled &&
                                  state.audioVisualizerChecked &&
                                  state.audioVisualizerSupported &&
                                  !state.hasAudioVisualizerPermission)
                                InkWell(
                                  borderRadius: retro != null
                                      ? BorderRadius.zero
                                      : BorderRadius.circular(20),
                                  onTap: () {
                                    TactileSoundHook.playTap();
                                    notifier.requestAudioVisualizerPermission();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: retro != null
                                          ? retro.panel
                                          : (isDark
                                              ? const Color(0xFF1C2026)
                                                  .withValues(alpha: 0.74)
                                              : Colors.white
                                                  .withValues(alpha: 0.74)),
                                      borderRadius: retro != null
                                          ? BorderRadius.zero
                                          : BorderRadius.circular(20),
                                      border: Border.all(
                                        color: retro?.ink ?? primary,
                                        width: retro != null ? 1.5 : 1.1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.graphic_eq_rounded,
                                          size: 14,
                                          color: retro?.ink ?? primary,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          l10n.pick('FFT REAL', 'LIVE FFT'),
                                          style: retro != null
                                              ? AppTheme.rsMatrixStyle(
                                                  fontSize: 11,
                                                  color: retro.ink,
                                                )
                                              : AppTheme.telemetryNumericStyle(
                                                  fontSize: 11,
                                                  color: inkColor,
                                                ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              if (widget.galaState.isBoosting)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: retro != null
                                        ? retro.inverseBg
                                        : primary.withValues(alpha: 0.22),
                                    borderRadius: retro != null
                                        ? BorderRadius.zero
                                        : BorderRadius.circular(20),
                                    border: Border.all(
                                      color: retro?.ink ?? primary,
                                      width: retro != null ? 1.5 : 1.2,
                                    ),
                                  ),
                                  child: Text(
                                    'GALA +${widget.galaState.appliedBoostSteps}',
                                    style: retro != null
                                        ? AppTheme.rsMatrixStyle(
                                            fontSize: 11,
                                            color: retro.inverseFg,
                                          )
                                        : AppTheme.telemetryNumericStyle(
                                            fontSize: 11,
                                            color: primary,
                                          ),
                                  ),
                                ),
                              if (!state.hasMediaPermission)
                                ElevatedButton.icon(
                                  style: retro != null
                                      ? ElevatedButton.styleFrom(
                                          backgroundColor: retro.panel,
                                          foregroundColor: retro.ink,
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: BorderRadius.zero,
                                            side: BorderSide.none,
                                          ),
                                          side: BorderSide(
                                            color: retro.ink,
                                            width: 1.5,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                        )
                                      : ElevatedButton.styleFrom(
                                          backgroundColor:
                                              isDark ? primary : inkColor,
                                          foregroundColor: isDark
                                              ? Colors.black
                                              : Colors.white,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                  onPressed:
                                      notifier.openMediaPermissionSettings,
                                  icon: const Icon(Icons.art_track_rounded,
                                      size: 16),
                                  label: Text(
                                    l10n.pick(
                                      'HABILITAR CARÁTULAS',
                                      'ENABLE ARTWORK',
                                    ),
                                    style: retro != null
                                        ? AppTheme.rsMatrixStyle(
                                            fontSize: 11.5,
                                            color: retro.ink,
                                          )
                                        : const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                            ],
                          ),

                          SizedBox(height: gapLg),

                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onDoubleTap: widget.gesturesEnabled
                                ? _handleDoubleTapPlayPause
                                : null,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Título de la canción centrado
                                Text(
                                  retro != null
                                      ? state.title.toUpperCase()
                                      : state.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: retro != null
                                      ? AppTheme.rsMatrixStyle(
                                          fontSize: titleSize,
                                          color: inkColor,
                                        )
                                      : AppTheme.renaultSportHeaderStyle(
                                          fontSize: titleSize,
                                          color: inkColor,
                                        ),
                                ),
                                const SizedBox(height: 4),

                                // Artista y álbum centrados
                                Text(
                                  state.album.isNotEmpty
                                      ? '${state.artist}  •  ${state.album}'
                                      : state.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: retro != null
                                      ? AppTheme.rsMatrixStyle(
                                          fontSize: artistSize,
                                          color: mutedInkColor,
                                        )
                                      : TextStyle(
                                          fontSize: artistSize,
                                          fontWeight: FontWeight.w600,
                                          color: mutedInkColor,
                                        ),
                                ),

                                if (widget.visualizerEnabled) ...[
                                  SizedBox(height: gapSm),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: contentW.clamp(220.0, 520.0),
                                    ),
                                    child: MultimediaSpectrumWidget(
                                      isActive: state.isPlaying &&
                                          !state.isMuted &&
                                          state.volumePercent > 0.01,
                                      volumePercent: state.volumePercent,
                                      isAttenuated: state.isAttenuated,
                                      trackSeed:
                                          '${state.title}|${state.artist}'
                                              .hashCode,
                                      reduceGpuEffects: reduceGpuEffects,
                                      cap30Fps: widget.cap30Fps,
                                      realtimeEnabled:
                                          state.hasAudioVisualizerPermission,
                                      primaryColor: primary,
                                      inkColor: inkColor,
                                      retro: retro,
                                      isDark: isDark,
                                      height: specHeight,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),

                          SizedBox(height: gapSm),

                          // Barra de progreso interactiva centrada
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              activeTrackColor: retro?.ink ?? inkColor,
                              inactiveTrackColor: retro != null
                                  ? retro.line
                                  : inkColor.withValues(alpha: 0.22),
                              thumbColor: retro?.accent ?? primary,
                              trackHeight: 8,
                              trackShape: retro != null
                                  ? const RectangularSliderTrackShape()
                                  : null,
                              thumbShape: retro != null
                                  ? const _RsBlockSliderThumbShape(
                                      width: 10,
                                      height: 20,
                                    )
                                  : const RoundSliderThumbShape(
                                      enabledThumbRadius: 10,
                                    ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 16,
                              ),
                            ),
                            child: Slider(
                              value: state.progressRatio,
                              min: 0.0,
                              max: 1.0,
                              onChanged: state.durationMs > 0
                                  ? (val) => notifier.seekToRatio(val)
                                  : null,
                              onChangeEnd: state.durationMs > 0
                                  ? (_) => TactileSoundHook.playTap()
                                  : null,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _FullArtworkCenteredPlayerCard._formatMs(
                                      state.positionMs),
                                  style: AppTheme.telemetryNumericStyle(
                                    fontSize: 13,
                                    color: mutedInkColor,
                                  ),
                                ),
                                Text(
                                  _FullArtworkCenteredPlayerCard._formatMs(
                                      state.durationMs),
                                  style: AppTheme.telemetryNumericStyle(
                                    fontSize: 13,
                                    color: mutedInkColor,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          SizedBox(height: gapSm),

                          // Controles Centrados adaptativos: Random, Anterior, Play/Pausa, Siguiente, Repeat
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _CenteredMediaButton(
                                  icon: Icons.shuffle_rounded,
                                  tooltip: l10n.pick(
                                      'Aleatorio (Random)', 'Shuffle'),
                                  size: auxSize,
                                  iconSize: auxSize * 0.48,
                                  active: state.shuffleEnabled,
                                  accentColor: primary,
                                  inkColor: inkColor,
                                  isDark: isDark,
                                  onTap: notifier.toggleShuffle,
                                ),
                                SizedBox(width: isNarrow ? 12 : 18),
                                _CenteredMediaButton(
                                  icon: Icons.skip_previous_rounded,
                                  tooltip: l10n.pick('Anterior', 'Previous'),
                                  size: skipSize,
                                  iconSize: skipSize * 0.52,
                                  accentColor: primary,
                                  inkColor: inkColor,
                                  isDark: isDark,
                                  onTap: () => notifier
                                      .sendMediaTransportCommand('previous'),
                                ),
                                SizedBox(width: isNarrow ? 14 : 22),
                                _CenteredMediaButton(
                                  icon: state.isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  tooltip: state.isPlaying
                                      ? l10n.pick('Pausar', 'Pause')
                                      : l10n.pick('Reproducir', 'Play'),
                                  size: playSize,
                                  iconSize: playSize * 0.55,
                                  isPrimaryFocal: true,
                                  reduceGpuEffects: reduceGpuEffects,
                                  accentColor: primary,
                                  inkColor: inkColor,
                                  isDark: isDark,
                                  onTap: () => notifier
                                      .sendMediaTransportCommand('play_pause'),
                                ),
                                SizedBox(width: isNarrow ? 14 : 22),
                                _CenteredMediaButton(
                                  icon: Icons.skip_next_rounded,
                                  tooltip: l10n.pick('Siguiente', 'Next'),
                                  size: skipSize,
                                  iconSize: skipSize * 0.52,
                                  accentColor: primary,
                                  inkColor: inkColor,
                                  isDark: isDark,
                                  onTap: () => notifier
                                      .sendMediaTransportCommand('next'),
                                ),
                                SizedBox(width: isNarrow ? 12 : 18),
                                _CenteredMediaButton(
                                  icon: state.repeatMode == MediaRepeatMode.one
                                      ? Icons.repeat_one_rounded
                                      : Icons.repeat_rounded,
                                  tooltip: switch (state.repeatMode) {
                                    MediaRepeatMode.off => l10n.pick(
                                        'Repetir: Desactivado', 'Repeat: Off'),
                                    MediaRepeatMode.all => l10n.pick(
                                        'Repetir: Lista', 'Repeat: All'),
                                    MediaRepeatMode.one => l10n.pick(
                                        'Repetir: 1 Canción',
                                        'Repeat: 1 Track'),
                                  },
                                  size: auxSize,
                                  iconSize: auxSize * 0.48,
                                  active:
                                      state.repeatMode != MediaRepeatMode.off,
                                  accentColor: primary,
                                  inkColor: inkColor,
                                  isDark: isDark,
                                  onTap: notifier.cycleRepeatMode,
                                ),
                              ],
                            ),
                          ),

                          if (widget.gesturesEnabled) ...[
                            SizedBox(height: gapSm),
                            Text(
                              l10n.pick(
                                '<< >> PISTA · BRILLO | VOL · 2X PLAY',
                                '<< >> TRACK · BRIGHT | VOL · 2X PLAY',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: retro != null
                                  ? AppTheme.rsMatrixStyle(
                                      fontSize: 10.0,
                                      color: mutedInkColor.withValues(
                                        alpha: 0.72,
                                      ),
                                    )
                                  : TextStyle(
                                      fontSize: 10.0,
                                      letterSpacing: 0.6,
                                      fontWeight: FontWeight.w600,
                                      color: mutedInkColor.withValues(
                                        alpha: 0.68,
                                      ),
                                    ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // 4. HUD temporal de gestos (solo lectura, no intercepta toques)
              if (_hudLabel != null)
                IgnorePointer(
                  child: Center(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: _hudVisible ? 1.0 : 0.0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: retro != null
                              ? retro.bg.withValues(alpha: 0.94)
                              : (isDark
                                  ? const Color(0xE60F1115)
                                  : const Color(0xE6FFFFFF)),
                          borderRadius: retro != null
                              ? BorderRadius.zero
                              : BorderRadius.circular(14),
                          border: Border.all(
                            color: retro?.ink ?? primary,
                            width: retro != null ? 2.0 : 1.4,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_hudIcon != null) ...[
                                  Icon(
                                    _hudIcon,
                                    size: 20,
                                    color: retro?.ink ?? primary,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Text(
                                  _hudLabel!,
                                  style: retro != null
                                      ? AppTheme.rsMatrixStyle(
                                          fontSize: 14,
                                          color: retro.ink,
                                        )
                                      : AppTheme.renaultSportHeaderStyle(
                                          fontSize: 14,
                                          color: inkColor,
                                        ),
                                ),
                              ],
                            ),
                            if (_hudProgress != null) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                width: 150,
                                child: LinearProgressIndicator(
                                  value: _hudProgress!.clamp(0.0, 1.0),
                                  minHeight: 6,
                                  borderRadius: retro != null
                                      ? BorderRadius.zero
                                      : BorderRadius.circular(4),
                                  backgroundColor: retro != null
                                      ? retro.line.withValues(alpha: 0.4)
                                      : inkColor.withValues(alpha: 0.16),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    retro?.ink ?? primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );

          if (!widget.gesturesEnabled) {
            return stackBody;
          }

          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) {
              _horizDragAccum = 0.0;
            },
            onHorizontalDragUpdate: (details) {
              _horizDragAccum += details.delta.dx;
            },
            onHorizontalDragEnd: (details) {
              final vx = details.primaryVelocity ?? 0.0;
              if (_horizDragAccum <= -52.0 || vx <= -300.0) {
                TactileSoundHook.playTap();
                unawaited(notifier.sendMediaTransportCommand('next'));
                _showHud(
                  label: l10n.pick('>> SIGUIENTE', '>> NEXT'),
                  icon: Icons.skip_next_rounded,
                );
              } else if (_horizDragAccum >= 52.0 || vx >= 300.0) {
                TactileSoundHook.playTap();
                unawaited(notifier.sendMediaTransportCommand('previous'));
                _showHud(
                  label: l10n.pick('<< ANTERIOR', '<< PREV'),
                  icon: Icons.skip_previous_rounded,
                );
              }
            },
            onVerticalDragStart: (details) {
              _vertIsBrightness = details.localPosition.dx < (maxW * 0.5);
              _vertVolAccum = 0.0;
              _vertDidAdjust = false;
              if (_vertIsBrightness) {
                final gen = ++_brightnessDragGen;
                notifier.readWindowBrightness().then((val) {
                  if (mounted && gen == _brightnessDragGen && !_vertDidAdjust) {
                    _brightnessLevel = val;
                  }
                });
              }
            },
            onVerticalDragUpdate: (details) {
              if (_vertIsBrightness) {
                final delta = -details.delta.dy / 220.0;
                _brightnessLevel = (_brightnessLevel + delta).clamp(0.06, 1.0);
                _vertDidAdjust = true;
                unawaited(notifier.setWindowBrightness(_brightnessLevel));
                _showHud(
                  label:
                      '${l10n.pick('BRILLO', 'BRIGHT')} ${(_brightnessLevel * 100).round()}%',
                  icon: Icons.brightness_6_rounded,
                  progress: _brightnessLevel,
                );
              } else {
                _vertVolAccum += details.delta.dy;
                var stepped = false;
                while (_vertVolAccum <= -26.0) {
                  _vertVolAccum += 26.0;
                  stepped = true;
                  _vertDidAdjust = true;
                  unawaited(notifier.adjustVolumeStep(1));
                }
                while (_vertVolAccum >= 26.0) {
                  _vertVolAccum -= 26.0;
                  stepped = true;
                  _vertDidAdjust = true;
                  unawaited(notifier.adjustVolumeStep(-1));
                }
                if (stepped) {
                  final pct = (widget.state.volumePercent * 100).round();
                  _showHud(
                    label: '${l10n.pick('VOL', 'VOL')} $pct%',
                    icon: Icons.volume_up_rounded,
                    progress: widget.state.volumePercent,
                  );
                }
              }
            },
            onVerticalDragEnd: (_) {
              if (_vertDidAdjust) {
                TactileSoundHook.playTap();
              }
            },
            child: stackBody,
          );
        },
      ),
    );
  }

  Widget _buildScrimLayer(
    bool isDark,
    RsRetroPalette? retro,
    bool reduceGpuEffects,
  ) {
    if (retro != null) {
      return Container(
        color: retro.bg.withValues(alpha: 0.88),
      );
    }
    final container = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? <Color>[
                  const Color(0xFF0F1115)
                      .withValues(alpha: reduceGpuEffects ? 0.78 : 0.62),
                  const Color(0xFF141820)
                      .withValues(alpha: reduceGpuEffects ? 0.86 : 0.74),
                  const Color(0xFF0B0E14)
                      .withValues(alpha: reduceGpuEffects ? 0.92 : 0.84),
                ]
              : <Color>[
                  Colors.white
                      .withValues(alpha: reduceGpuEffects ? 0.78 : 0.62),
                  const Color(0xFFF1F5F9)
                      .withValues(alpha: reduceGpuEffects ? 0.86 : 0.74),
                  const Color(0xFFE2E8F0)
                      .withValues(alpha: reduceGpuEffects ? 0.92 : 0.80),
                ],
        ),
      ),
    );

    if (reduceGpuEffects) {
      return container;
    }

    return BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
      child: container,
    );
  }
}

class _MultimediaDspShortcutPill extends StatelessWidget {
  final MultimediaDspShortcutConfig shortcut;
  final InstalledCabinApp? installedApp;
  final RsRetroPalette? retro;
  final Color primary;
  final Color inkColor;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _MultimediaDspShortcutPill({
    required this.shortcut,
    required this.installedApp,
    required this.retro,
    required this.primary,
    required this.inkColor,
    required this.isDark,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final configured = shortcut.isConfigured;
    final label = configured
        ? (shortcut.appLabel ?? installedApp?.label ?? 'DSP')
        : (retro != null ? 'DSP · CONFIG' : 'DSP / EQ');
    final tooltip = configured
        ? l10n.pick(
            'Tocar: abrir $label · Mantener: cambiar app',
            'Tap: open $label · Hold: change app',
          )
        : l10n.pick(
            'Tocar: elegir app de DSP o cualquier aplicación',
            'Tap: pick a DSP app or any installed app',
          );

    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: const ValueKey<String>('multimedia_dsp_shortcut_button'),
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius:
            retro != null ? BorderRadius.zero : BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: retro != null
                ? retro!.panel
                : (isDark
                    ? const Color(0xFF1C2026).withValues(alpha: 0.74)
                    : Colors.white.withValues(alpha: 0.72)),
            borderRadius:
                retro != null ? BorderRadius.zero : BorderRadius.circular(20),
            border: Border.all(
              color: retro != null
                  ? (configured ? retro!.ink : retro!.line)
                  : (configured
                      ? primary.withValues(alpha: 0.75)
                      : inkColor.withValues(alpha: 0.22)),
              width: retro != null ? 1.5 : 1.1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (configured &&
                  installedApp?.iconBytes != null &&
                  installedApp!.iconBytes!.isNotEmpty)
                ClipRRect(
                  borderRadius: retro != null
                      ? BorderRadius.zero
                      : BorderRadius.circular(4),
                  child: Image.memory(
                    installedApp!.iconBytes!,
                    width: 17,
                    height: 17,
                    cacheWidth: 48,
                    cacheHeight: 48,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                )
              else
                Icon(
                  Icons.equalizer_rounded,
                  size: 16.5,
                  color: retro?.ink ?? primary,
                ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  retro != null ? label.toUpperCase() : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: retro != null
                      ? AppTheme.rsMatrixStyle(
                          fontSize: 11.5,
                          color: retro!.ink,
                        )
                      : AppTheme.telemetryNumericStyle(
                          fontSize: 11.5,
                          color: inkColor,
                        ),
                ),
              ),
              if (!configured) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.add_rounded,
                  size: 14.5,
                  color: retro?.accent ?? primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FallbackBackdrop extends StatelessWidget {
  final Color primary;
  final bool isDark;
  final RsRetroPalette? retro;

  const _FallbackBackdrop({
    required this.primary,
    required this.isDark,
    this.retro,
  });

  @override
  Widget build(BuildContext context) {
    if (retro != null) {
      return Container(
        color: retro!.bg,
        child: Center(
          child: Icon(
            Icons.album_rounded,
            size: 200,
            color: retro!.line.withValues(alpha: 0.35),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? <Color>[
                  primary.withValues(alpha: 0.35),
                  const Color(0xFF1C2026),
                  const Color(0xFF0F1115),
                ]
              : <Color>[
                  primary.withValues(alpha: 0.45),
                  const Color(0xFF94A3B8),
                  const Color(0xFFCBD5E1),
                ],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.album_rounded,
          size: 220,
          color: Colors.white.withValues(alpha: isDark ? 0.10 : 0.25),
        ),
      ),
    );
  }
}

class _CenteredMediaButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final double size;
  final double iconSize;
  final Color accentColor;
  final Color inkColor;
  final bool isDark;
  final bool isPrimaryFocal;
  final bool active;
  final bool reduceGpuEffects;
  final VoidCallback onTap;

  const _CenteredMediaButton({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.iconSize,
    required this.accentColor,
    required this.inkColor,
    required this.isDark,
    required this.onTap,
    this.isPrimaryFocal = false,
    this.active = false,
    this.reduceGpuEffects = false,
  });

  @override
  Widget build(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) {
      final filled = isPrimaryFocal || active;
      final bgColor = filled ? retro.inverseBg : retro.panel;
      final fgColor = filled ? retro.inverseFg : retro.ink;
      return Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          customBorder: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.rectangle,
              color: bgColor,
              border: Border.all(
                color: retro.ink,
                width: isPrimaryFocal ? 2.5 : 1.8,
              ),
            ),
            child: Icon(icon, size: iconSize, color: fgColor),
          ),
        ),
      );
    }

    final bgColor = isPrimaryFocal
        ? inkColor
        : active
            ? accentColor
            : (isDark
                ? const Color(0xFF1C2026).withValues(alpha: 0.74)
                : Colors.white.withValues(alpha: 0.68));
    final fgColor = isPrimaryFocal
        ? (isDark ? const Color(0xFF0F1115) : Colors.white)
        : active
            ? (isDark ? Colors.black : Colors.white)
            : inkColor;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bgColor,
            border: Border.all(
              color: isPrimaryFocal || active
                  ? Colors.transparent
                  : inkColor.withValues(alpha: 0.18),
              width: 1.4,
            ),
            boxShadow: (isPrimaryFocal && !reduceGpuEffects)
                ? <BoxShadow>[
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isDark ? 0.45 : 0.30),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Icon(icon, size: iconSize, color: fgColor),
        ),
      ),
    );
  }
}

class _RsBlockSliderThumbShape extends SliderComponentShape {
  final double width;
  final double height;

  const _RsBlockSliderThumbShape({
    this.width = 10,
    this.height = 20,
  });

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => Size(width, height);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    final rect = Rect.fromCenter(center: center, width: width, height: height);
    final fill = Paint()
      ..color = sliderTheme.thumbColor ?? const Color(0xFFFF651A)
      ..style = PaintingStyle.fill;
    final border = Paint()
      ..color = sliderTheme.activeTrackColor ?? const Color(0xFFFF651A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(rect, fill);
    canvas.drawRect(rect, border);
  }
}

/// Barra inferior de Volumen con **ATT** en el lado izquierdo y control adaptativo según dispositivo.
class _VolumeBarWithLeftAtt extends StatelessWidget {
  final MultimediaHubState state;
  final MultimediaHubNotifier notifier;
  final bool reduceGpuEffects;
  final VolumeControlMode volumeMode;

  const _VolumeBarWithLeftAtt({
    required this.state,
    required this.notifier,
    required this.reduceGpuEffects,
    required this.volumeMode,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context);
    final primary = retro?.ink ?? Theme.of(context).colorScheme.primary;
    final pctInt = (state.volumePercent * 100).round();
    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = isPortrait || constraints.maxWidth < 540;

        return Card(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 16,
              vertical: 10,
            ),
            child: Row(
              children: [
                // 1. Botón ATT al lado IZQUIERDO (-75% con 1 toque / restaurar con otro)
                InkWell(
                  onTap: notifier.toggleAttenuation,
                  borderRadius: retro != null
                      ? BorderRadius.zero
                      : BorderRadius.circular(12),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 10 : 16,
                      vertical: isCompact ? 8 : 10,
                    ),
                    decoration: BoxDecoration(
                      color: retro != null
                          ? (state.isAttenuated ? retro.inverseBg : retro.panel)
                          : (state.isAttenuated
                              ? RenaultSportPalette.siriusLiquidYellow
                              : RenaultSportPalette.siriusLiquidYellow
                                  .withValues(alpha: 0.14)),
                      borderRadius: retro != null
                          ? BorderRadius.zero
                          : BorderRadius.circular(12),
                      border: Border.all(
                        color: retro?.ink ??
                            RenaultSportPalette.siriusLiquidYellow,
                        width: retro != null ? 2.0 : 1.8,
                      ),
                      boxShadow: (retro == null &&
                              state.isAttenuated &&
                              !reduceGpuEffects)
                          ? <BoxShadow>[
                              BoxShadow(
                                color: RenaultSportPalette.siriusLiquidYellow
                                    .withValues(alpha: 0.4),
                                blurRadius: 10,
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.graphic_eq_rounded,
                          size: isCompact ? 15 : 17,
                          color: retro != null
                              ? (state.isAttenuated
                                  ? retro.inverseFg
                                  : retro.ink)
                              : (state.isAttenuated
                                  ? Colors.black
                                  : RenaultSportPalette.siriusLiquidYellow),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'ATT',
                          style: retro != null
                              ? AppTheme.rsMatrixStyle(
                                  fontSize: isCompact ? 12 : 13,
                                  color: state.isAttenuated
                                      ? retro.inverseFg
                                      : retro.ink,
                                )
                              : AppTheme.renaultSportHeaderStyle(
                                  fontSize: isCompact ? 12 : 13,
                                  color: state.isAttenuated
                                      ? Colors.black
                                      : RenaultSportPalette.siriusLiquidYellow,
                                ),
                        ),
                      ],
                    ),
                  ),
                ),

                SizedBox(width: isCompact ? 4 : 12),

                // 2. Botón Bajar Volumen (-)
                IconButton(
                  tooltip: l10n.pick('Bajar Volumen', 'Volume Down'),
                  color: retro?.ink,
                  style: retro != null
                      ? IconButton.styleFrom(
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        )
                      : null,
                  visualDensity: isCompact
                      ? VisualDensity.compact
                      : VisualDensity.standard,
                  padding: EdgeInsets.all(isCompact ? 4 : 8),
                  constraints: isCompact
                      ? const BoxConstraints(minWidth: 34, minHeight: 34)
                      : null,
                  onPressed: () => notifier.adjustVolumeStep(-1),
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),

                // 3. Slider de Volumen Físico (silencioso, sin popup de sistema)
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 10,
                      trackShape: retro != null
                          ? const RectangularSliderTrackShape()
                          : null,
                      activeTrackColor: retro?.ink,
                      inactiveTrackColor: retro?.line,
                      thumbColor: retro?.accent,
                      thumbShape: retro != null
                          ? const _RsBlockSliderThumbShape(
                              width: 12,
                              height: 24,
                            )
                          : const RoundSliderThumbShape(
                              enabledThumbRadius: 12,
                            ),
                    ),
                    child: Slider(
                      value: state.volumePercent,
                      min: 0.0,
                      max: 1.0,
                      divisions: state.maxStep > 0 ? state.maxStep : 15,
                      onChanged: (val) => notifier.setTabletVolume(val),
                      onChangeEnd: (_) => TactileSoundHook.playTap(),
                    ),
                  ),
                ),

                // 4. Botón Subir Volumen (+)
                IconButton(
                  tooltip: l10n.pick('Subir Volumen', 'Volume Up'),
                  color: retro?.ink,
                  style: retro != null
                      ? IconButton.styleFrom(
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.zero,
                          ),
                        )
                      : null,
                  visualDensity: isCompact
                      ? VisualDensity.compact
                      : VisualDensity.standard,
                  padding: EdgeInsets.all(isCompact ? 4 : 8),
                  constraints: isCompact
                      ? const BoxConstraints(minWidth: 34, minHeight: 34)
                      : null,
                  onPressed: () => notifier.adjustVolumeStep(1),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),

                if (state.isHeadUnitVolume ||
                    state.isVolumeFixed ||
                    volumeMode != VolumeControlMode.standard) ...[
                  const SizedBox(width: 2),
                  IconButton(
                    tooltip: l10n.pick(
                      'Panel de volumen del sistema / MCU',
                      'System / MCU volume panel',
                    ),
                    style: retro != null
                        ? IconButton.styleFrom(
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.zero,
                            ),
                          )
                        : null,
                    visualDensity: isCompact
                        ? VisualDensity.compact
                        : VisualDensity.standard,
                    padding: EdgeInsets.all(isCompact ? 4 : 8),
                    constraints: isCompact
                        ? const BoxConstraints(minWidth: 34, minHeight: 34)
                        : null,
                    onPressed: notifier.openSystemVolumePanel,
                    icon: Icon(
                      Icons.speaker_rounded,
                      color: primary,
                    ),
                  ),
                ],

                // 5. En vertical / pantallas compactas ocultamos % e icono para dar amplitud al slider
                if (!isCompact) ...[
                  const SizedBox(width: 6),
                  Icon(
                    state.isAttenuated
                        ? Icons.volume_down_rounded
                        : (pctInt == 0
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded),
                    color: state.isAttenuated
                        ? (retro?.accent ??
                            RenaultSportPalette.siriusLiquidYellow)
                        : primary,
                    size: 22,
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 46,
                    child: Text(
                      '$pctInt%',
                      textAlign: TextAlign.right,
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 14.5,
                              color:
                                  state.isAttenuated ? retro.accent : retro.ink,
                            )
                          : AppTheme.telemetryNumericStyle(
                              fontSize: 14.5,
                              color: state.isAttenuated
                                  ? RenaultSportPalette.siriusLiquidYellow
                                  : primary,
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
