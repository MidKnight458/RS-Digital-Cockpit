import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_l10n.dart';

/// Sonidos táctiles sintetizados inspirados en Vehicle Console / Renault LCD.
enum TactileButtonSound {
  off('off', 'Desactivado', 'Off'),
  soft('soft', 'Clic suave', 'Soft click'),
  lcd('lcd', 'Pitido LCD', 'LCD beep'),
  chime('chime', 'Doble tono', 'Twin chime');

  final String id;
  final String labelEs;
  final String labelEn;

  const TactileButtonSound(this.id, this.labelEs, this.labelEn);

  String localizedLabel(AppL10n l10n) => l10n.pick(labelEs, labelEn);

  static TactileButtonSound fromId(String? id) {
    return TactileButtonSound.values.firstWhere(
      (s) => s.id == id,
      orElse: () => TactileButtonSound.soft,
    );
  }
}

/// Estado persistente de los sonidos táctiles de botones.
class TactileSoundSettings {
  final TactileButtonSound sound;
  final int volumePercent;

  const TactileSoundSettings({
    this.sound = TactileButtonSound.soft,
    this.volumePercent = 30,
  });

  TactileSoundSettings normalized() {
    return TactileSoundSettings(
      sound: sound,
      volumePercent: volumePercent.clamp(0, 100),
    );
  }

  TactileSoundSettings copyWith({
    TactileButtonSound? sound,
    int? volumePercent,
  }) {
    return TactileSoundSettings(
      sound: sound ?? this.sound,
      volumePercent: volumePercent ?? this.volumePercent,
    ).normalized();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TactileSoundSettings &&
        other.sound == sound &&
        other.volumePercent == volumePercent;
  }

  @override
  int get hashCode => Object.hash(sound, volumePercent);
}

/// Hook estático que conecta clics globales de Flutter (`SystemSound.play(click)` y
/// controles sin `InkWell`) con el [TactileSoundNotifier] activo.
class TactileSoundHook {
  TactileSoundHook._();

  static TactileSoundNotifier? _activeNotifier;
  static TactileSoundSettings _activeSettings = const TactileSoundSettings();
  static VoidCallback? _testClickOverride;
  static bool _isActive = false;

  static bool get isActive => _isActive;

  static void register(
    TactileSoundNotifier notifier,
    TactileSoundSettings settings,
  ) {
    _activeNotifier = notifier;
    updateActive(settings);
  }

  static void updateActive(TactileSoundSettings settings) {
    _activeSettings = settings;
    _isActive =
        settings.sound != TactileButtonSound.off && settings.volumePercent > 0;
  }

  static void unregister(TactileSoundNotifier notifier) {
    if (identical(_activeNotifier, notifier)) {
      _activeNotifier = null;
      _activeSettings = const TactileSoundSettings();
      _isActive = false;
    }
  }

  @visibleForTesting
  static void setTestHarness({
    required bool active,
    VoidCallback? onClick,
  }) {
    _isActive = active;
    _testClickOverride = onClick;
  }

  @visibleForTesting
  static void clearTestHarness() {
    _testClickOverride = null;
    if (_activeNotifier != null) {
      _isActive = _activeSettings.sound != TactileButtonSound.off &&
          _activeSettings.volumePercent > 0;
    } else {
      _isActive = false;
    }
  }

  static void dispatchSystemClick() {
    final testCb = _testClickOverride;
    if (testCb != null) {
      testCb();
      return;
    }
    _activeNotifier?.playTap();
  }

  static void playTap() {
    final testCb = _testClickOverride;
    if (testCb != null) {
      testCb();
      return;
    }
    _activeNotifier?.playTap();
  }
}

/// Envoltorio de [BinaryMessenger] que intercepta `SystemSound.play(click)` en
/// `SystemChannels.platform` para que TODOS los botones Material reproduzcan el
/// sonido táctil configurado sin duplicar el clic nativo del sistema Android.
class TactileClickBinaryMessenger extends BinaryMessenger {
  final BinaryMessenger _delegate;
  static const JSONMethodCodec _platformCodec = JSONMethodCodec();

  const TactileClickBinaryMessenger(this._delegate);

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (channel == SystemChannels.platform.name && message != null) {
      try {
        final call = _platformCodec.decodeMethodCall(message);
        if (call.method == 'SystemSound.play' &&
            call.arguments == SystemSoundType.click.toString()) {
          TactileSoundHook.dispatchSystemClick();
          if (TactileSoundHook.isActive) {
            return Future<ByteData?>.value(
              _platformCodec.encodeSuccessEnvelope(null),
            );
          }
        }
      } catch (_) {}
    }
    return _delegate.send(channel, message);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) {
    _delegate.setMessageHandler(channel, handler);
  }

  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    ui.PlatformMessageResponseCallback? callback,
  ) async {
    ServicesBinding.instance.channelBuffers.push(
      channel,
      data,
      (ByteData? response) => callback?.call(response),
    );
  }
}

/// Reproductor nativo (Android AudioTrack) y gestor de preferencias de clic táctil.
class TactileSoundNotifier extends Notifier<TactileSoundSettings> {
  static const MethodChannel _channel =
      MethodChannel('com.renaultsport.clio172/launcher');
  static const String _prefSoundKey = 'rs_tactile_sound_v1';
  static const String _prefVolumeKey = 'rs_tactile_sound_vol_v1';

  DateTime _lastTapAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  TactileSoundSettings build() {
    const initial = TactileSoundSettings();
    TactileSoundHook.register(this, initial);
    ref.onDispose(() => TactileSoundHook.unregister(this));
    _loadSaved();
    return initial;
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedId = prefs.getString(_prefSoundKey);
      final savedVol = prefs.getInt(_prefVolumeKey);
      if (savedId != null || savedVol != null) {
        final next = state
            .copyWith(
              sound: savedId != null
                  ? TactileButtonSound.fromId(savedId)
                  : state.sound,
              volumePercent: savedVol ?? state.volumePercent,
            )
            .normalized();
        state = next;
        TactileSoundHook.updateActive(next);
      }
    } catch (_) {}
  }

  Future<void> setSound(TactileButtonSound nextSound) async {
    final next = state.copyWith(sound: nextSound);
    state = next;
    TactileSoundHook.updateActive(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefSoundKey, nextSound.id);
    } catch (_) {}
    if (nextSound != TactileButtonSound.off) {
      await preview(nextSound, next.volumePercent);
    }
  }

  Future<void> setVolumePercent(int nextVolume) async {
    final clamped = nextVolume.clamp(0, 100);
    final next = state.copyWith(volumePercent: clamped);
    state = next;
    TactileSoundHook.updateActive(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefVolumeKey, clamped);
    } catch (_) {}
  }

  /// Dispara el sonido táctil configurado con protección anti-rebote (55 ms).
  Future<void> playTap() async {
    if (state.sound == TactileButtonSound.off || state.volumePercent <= 0) {
      return;
    }
    final now = DateTime.now();
    if (now.difference(_lastTapAt).inMilliseconds < 55) {
      return;
    }
    _lastTapAt = now;
    unawaited(_invokeNative(state.sound, state.volumePercent));
  }

  /// Reproduce una vista previa inmediata con el sonido y volumen elegidos.
  Future<void> preview(TactileButtonSound sound, int volumePercent) async {
    if (sound == TactileButtonSound.off || volumePercent <= 0) return;
    await _invokeNative(
      sound,
      volumePercent.clamp(0, 100),
      bypassCooldown: true,
    );
  }

  Future<void> _invokeNative(
    TactileButtonSound sound,
    int volumePercent, {
    bool bypassCooldown = false,
  }) async {
    try {
      await _channel.invokeMethod<bool>(
        'playButtonSound',
        <String, dynamic>{
          'soundId': sound.id,
          'volume': volumePercent.clamp(0, 100) / 100.0,
          'bypassCooldown': bypassCooldown,
        },
      );
    } catch (_) {}
  }
}

final tactileSoundProvider =
    NotifierProvider<TactileSoundNotifier, TactileSoundSettings>(
  TactileSoundNotifier.new,
);
