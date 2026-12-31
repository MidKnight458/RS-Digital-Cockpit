import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_l10n.dart';
import '../models/app_settings_models.dart';

/// Categorías del menú unificado **AJUSTES**.
enum SettingsCategory {
  accountUpdates(
    'Cuenta, Nube y App',
    'Respaldo Firebase opcional, notificaciones y actualizaciones GitHub',
    'CLOUD',
  ),
  displayPerformance(
    'Pantalla y Rendimiento',
    'Modo pantalla automotriz, FPS, mapa ligero, tema y reposo',
    'DISPLAY',
  ),
  cockpitCards(
    'Tarjetas del Cockpit',
    'Quitar, reemplazar o intercambiar paneles junto al tacómetro',
    'CARDS',
  ),
  vehicleEngine(
    'Vehículo y Motor',
    'Carátulas, umbrales térmicos/VVT/Shift-Light y alertas de cabina',
    'ENGINE',
  ),
  obdConnection(
    'OBD-II y Conexión',
    'Auto-conexión ELM327, Blackbox automática y simulador de pista',
    'OBD2',
  ),
  audioLauncher(
    'Audio y Car Launcher',
    'Volumen en pantallas chinas, diagnóstico hardware y launcher Android',
    'AUDIO',
  );

  final String title;
  final String subtitle;
  final String shortTag;

  const SettingsCategory(this.title, this.subtitle, this.shortTag);

  String localizedTitle(AppL10n l10n) => switch (this) {
        SettingsCategory.displayPerformance =>
          l10n.pick('Pantalla y Rendimiento', 'Display & Performance'),
        SettingsCategory.cockpitCards =>
          l10n.pick('Tarjetas del Cockpit', 'Cockpit Cards'),
        SettingsCategory.vehicleEngine =>
          l10n.pick('Vehículo y Motor', 'Vehicle & Engine'),
        SettingsCategory.obdConnection =>
          l10n.pick('OBD-II y Conexión', 'OBD-II & Connection'),
        SettingsCategory.audioLauncher =>
          l10n.pick('Audio y Car Launcher', 'Audio & Car Launcher'),
        SettingsCategory.accountUpdates =>
          l10n.pick('Cuenta, Nube y App', 'Account, Cloud & App'),
      };

  String localizedSubtitle(AppL10n l10n) => switch (this) {
        SettingsCategory.displayPerformance => l10n.pick(
            'Modo pantalla automotriz, FPS, mapa ligero, tema y reposo',
            'Car display performance mode, FPS cap, lite map, theme & wake lock',
          ),
        SettingsCategory.cockpitCards => l10n.pick(
            'Quitar, reemplazar o intercambiar paneles junto al tacómetro',
            'Remove, replace or swap panels beside the main tachometer',
          ),
        SettingsCategory.vehicleEngine => l10n.pick(
            'Carátulas, umbrales térmicos/VVT/Shift-Light y alertas de cabina',
            'Dial skins, thermal/VVT/Shift-Light thresholds and cabin alerts',
          ),
        SettingsCategory.obdConnection => l10n.pick(
            'Auto-conexión ELM327, Blackbox automática y simulador de pista',
            'ELM327 auto-connect, auto Blackbox saving and track simulator',
          ),
        SettingsCategory.audioLauncher => l10n.pick(
            'Volumen en pantallas automotrices, diagnóstico y launcher Android',
            'Head-unit volume control, hardware diagnostics and Android launcher',
          ),
        SettingsCategory.accountUpdates => l10n.pick(
            'Respaldo Firebase opcional, notificaciones y actualizaciones GitHub',
            'Optional Firebase backup, mileage alerts and GitHub updates',
          ),
      };
}

class SelectedSettingsCategoryNotifier extends Notifier<SettingsCategory> {
  @override
  SettingsCategory build() => SettingsCategory.accountUpdates;

  void select(SettingsCategory category) => state = category;
}

final selectedSettingsCategoryProvider =
    NotifierProvider<SelectedSettingsCategoryNotifier, SettingsCategory>(
  SelectedSettingsCategoryNotifier.new,
);

class SettingsMobileDetailOpenNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setOpen(bool open) => state = open;
}

final settingsMobileDetailOpenProvider =
    NotifierProvider<SettingsMobileDetailOpenNotifier, bool>(
  SettingsMobileDetailOpenNotifier.new,
);

/// Controlador global de ajustes, detección hardware Android y tarjetas modulares.
class AppSettingsNotifier extends Notifier<AppSettingsState> {
  static const String _prefSettingsKey = 'rs_app_settings_v1';
  static const MethodChannel _launcherChannel =
      MethodChannel('com.renaultsport.clio172/launcher');

  @override
  AppSettingsState build() {
    _initializeSettingsAndHardware();
    return const AppSettingsState();
  }

  Future<void> _initializeSettingsAndHardware() async {
    var current = await _loadPersistedSettings();
    final hw = await _queryHardwareProfile();

    if (hw.loaded) {
      final recommended = hw.recommendedDefaults();
      current = current.copyWith(
        hardwareProfile: hw,
        performanceMode: current.hasCustomPerformanceSetting
            ? current.performanceMode
            : recommended.performanceMode,
        cockpitLayout: current.hasCustomCockpitLayout
            ? current.cockpitLayout
            : recommended.layout,
      );
    }

    state = current;
  }

  Future<AppSettingsState> _loadPersistedSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefSettingsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return AppSettingsState.fromJson(decoded);
        }
      }
    } catch (_) {}
    return const AppSettingsState();
  }

  Future<DeviceHardwareProfile> _queryHardwareProfile() async {
    try {
      final raw = await _launcherChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getDeviceHardwareProfile',
      );
      if (raw != null) {
        return DeviceHardwareProfile.fromChannelMap(raw);
      }
    } catch (_) {}
    return const DeviceHardwareProfile();
  }

  Future<void> refreshHardwareProfile() async {
    final hw = await _queryHardwareProfile();
    if (hw.loaded) {
      state = state.copyWith(hardwareProfile: hw);
    }
  }

  Future<void> _persist(AppSettingsState next) async {
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefSettingsKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  Future<void> setPerformanceMode(bool enabled) async {
    await _persist(
      state.copyWith(
        performanceMode: enabled,
        hasCustomPerformanceSetting: true,
      ),
    );
  }

  Future<void> setTachometer30FpsCap(bool enabled) async {
    await _persist(
      state.copyWith(
        tachometer30FpsCap: enabled,
        hasCustomPerformanceSetting: true,
      ),
    );
  }

  Future<void> setMiniMap2dLite(bool enabled) async {
    await _persist(
      state.copyWith(
        miniMap2dLite: enabled,
        hasCustomPerformanceSetting: true,
      ),
    );
  }

  Future<void> setVolumeControlMode(VolumeControlMode mode) async {
    await _persist(state.copyWith(volumeControlMode: mode));
  }

  Future<void> setShowMultimediaVolumeBar(bool visible) async {
    await _persist(state.copyWith(showMultimediaVolumeBar: visible));
  }

  Future<void> setSpeedSourceMode(SpeedSourceMode mode) async {
    await _persist(state.copyWith(speedSourceMode: mode));
  }

  Future<void> setSpeedAutoVolume(SpeedAutoVolumeSettings next) async {
    await _persist(state.copyWith(speedAutoVolume: next.normalized()));
  }

  Future<void> setMultimediaGesturesEnabled(bool enabled) async {
    await _persist(state.copyWith(multimediaGesturesEnabled: enabled));
  }

  Future<void> setMultimediaVisualizerEnabled(bool enabled) async {
    await _persist(state.copyWith(multimediaVisualizerEnabled: enabled));
  }

  Future<void> setMultimediaDspShortcutVisible(bool visible) async {
    await _persist(
      state.copyWith(
        multimediaDspShortcut: state.multimediaDspShortcut.copyWith(
          visible: visible,
        ),
      ),
    );
  }

  Future<void> setMultimediaDspShortcutApp({
    required String packageName,
    String? activityName,
    required String appLabel,
  }) async {
    final trimmedPkg = packageName.trim();
    if (trimmedPkg.isEmpty) return;
    final trimmedAct = activityName?.trim();
    final trimmedLabel = appLabel.trim();
    await _persist(
      state.copyWith(
        multimediaDspShortcut: state.multimediaDspShortcut.copyWith(
          packageName: trimmedPkg,
          activityName:
              (trimmedAct != null && trimmedAct.isNotEmpty) ? trimmedAct : null,
          appLabel: trimmedLabel.isNotEmpty
              ? trimmedLabel
              : trimmedPkg.split('.').last,
        ),
      ),
    );
  }

  Future<void> clearMultimediaDspShortcutApp() async {
    await _persist(
      state.copyWith(
        multimediaDspShortcut: state.multimediaDspShortcut.copyWith(
          clearApp: true,
        ),
      ),
    );
  }

  Future<void> setOpenHeadunitSettings(OpenHeadunitSettings next) async {
    await _persist(state.copyWith(openHeadunit: next));
  }

  Future<void> setKeepScreenOnMode(KeepScreenOnMode mode) async {
    await _persist(state.copyWith(keepScreenOnMode: mode));
  }

  Future<void> setTopSideCard(CockpitCardType card) async {
    await _persist(
      state.copyWith(
        cockpitLayout: state.cockpitLayout.copyWith(topSideCard: card),
        hasCustomCockpitLayout: true,
      ),
    );
  }

  Future<void> setBottomSideCard(CockpitCardType card) async {
    await _persist(
      state.copyWith(
        cockpitLayout: state.cockpitLayout.copyWith(bottomSideCard: card),
        hasCustomCockpitLayout: true,
      ),
    );
  }

  Future<void> swapSideCards() async {
    await _persist(
      state.copyWith(
        cockpitLayout: state.cockpitLayout.swapped(),
        hasCustomCockpitLayout: true,
      ),
    );
  }

  Future<void> applyCockpitPreset(CockpitLayoutConfig preset) async {
    await _persist(
      state.copyWith(
        cockpitLayout: preset,
        hasCustomCockpitLayout: true,
      ),
    );
  }

  Future<void> openSystemVolumePanel() async {
    try {
      await _launcherChannel.invokeMethod<Map<dynamic, dynamic>>(
        'openSystemVolumePanel',
      );
    } catch (_) {}
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettingsState>(
  AppSettingsNotifier.new,
);
