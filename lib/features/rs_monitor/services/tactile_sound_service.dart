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

/// Reproductor nativo (Android AudioTrack) y gestor de preferencias de clic táctil.
class TactileSoundNotifier extends Notifier<TactileSoundSettings> {
  static const MethodChannel _channel =
      MethodChannel('com.renaultsport.clio172/launcher');
  static const String _prefSoundKey = 'rs_tactile_sound_v1';
  static const String _prefVolumeKey = 'rs_tactile_sound_vol_v1';

  DateTime _lastTapAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  TactileSoundSettings build() {
    _loadSaved();
    return const TactileSoundSettings();
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedId = prefs.getString(_prefSoundKey);
      final savedVol = prefs.getInt(_prefVolumeKey);
      if (savedId != null || savedVol != null) {
        state = state
            .copyWith(
              sound: savedId != null
                  ? TactileButtonSound.fromId(savedId)
                  : state.sound,
              volumePercent: savedVol ?? state.volumePercent,
            )
            .normalized();
      }
    } catch (_) {}
  }

  Future<void> setSound(TactileButtonSound nextSound) async {
    state = state.copyWith(sound: nextSound);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefSoundKey, nextSound.id);
    } catch (_) {}
    if (nextSound != TactileButtonSound.off) {
      await preview(nextSound, state.volumePercent);
    }
  }

  Future<void> setVolumePercent(int nextVolume) async {
    final clamped = nextVolume.clamp(0, 100);
    state = state.copyWith(volumePercent: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefVolumeKey, clamped);
    } catch (_) {}
  }

  /// Dispara el sonido táctil configurado con protección anti-rebote (40 ms).
  Future<void> playTap() async {
    if (state.sound == TactileButtonSound.off || state.volumePercent <= 0) {
      return;
    }
    final now = DateTime.now();
    if (now.difference(_lastTapAt).inMilliseconds < 40) {
      return;
    }
    _lastTapAt = now;
    await _invokeNative(state.sound, state.volumePercent);
  }

  /// Reproduce una vista previa inmediata con el sonido y volumen elegidos.
  Future<void> preview(TactileButtonSound sound, int volumePercent) async {
    if (sound == TactileButtonSound.off || volumePercent <= 0) return;
    await _invokeNative(sound, volumePercent.clamp(0, 100));
  }

  Future<void> _invokeNative(
    TactileButtonSound sound,
    int volumePercent,
  ) async {
    try {
      await _channel.invokeMethod<bool>(
        'playButtonSound',
        <String, dynamic>{
          'soundId': sound.id,
          'volume': volumePercent.clamp(0, 100) / 100.0,
        },
      );
    } catch (_) {}
  }
}

final tactileSoundProvider =
    NotifierProvider<TactileSoundNotifier, TactileSoundSettings>(
  TactileSoundNotifier.new,
);
