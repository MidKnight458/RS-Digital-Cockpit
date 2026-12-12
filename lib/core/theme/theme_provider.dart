import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_theme.dart';

/// Notifier para gestionar el Tema Dinámico (Night Stage, Daylight Cup o Auto del Sistema Android)
/// Cumplimiento estricto: Gestión 100% reactiva mediante Notifier de Riverpod.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const String _legacyPrefKey = 'clio_rs_theme_mode';
  static const String _prefModeKey = 'clio_rs_theme_mode_v2';

  @override
  ThemeMode build() {
    _loadSavedTheme();
    return ThemeMode.system;
  }

  Future<void> _loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedMode = prefs.getString(_prefModeKey);
      if (savedMode != null) {
        switch (savedMode) {
          case 'system':
            state = ThemeMode.system;
            return;
          case 'light':
            state = ThemeMode.light;
            return;
          case 'dark':
            state = ThemeMode.dark;
            return;
        }
      }

      if (prefs.containsKey(_legacyPrefKey)) {
        final isLight = prefs.getBool(_legacyPrefKey) ?? false;
        final migrated = isLight ? ThemeMode.light : ThemeMode.dark;
        state = migrated;
        await prefs.setString(_prefModeKey, migrated.name);
      }
    } catch (_) {
      // Fallback defensivo en caso de error de lectura local
    }
  }

  Future<void> toggleTheme() async {
    final nextMode = switch (state) {
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.light => ThemeMode.system,
      ThemeMode.system => ThemeMode.dark,
    };
    await setThemeMode(nextMode);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefModeKey, mode.name);
      if (mode != ThemeMode.system) {
        await prefs.setBool(_legacyPrefKey, mode == ThemeMode.light);
      }
    } catch (_) {}
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Notifier para el Skin de los Relojes (Sagem 2004, Ragnotti Cup, Clio V6)
class ClusterSkinNotifier extends Notifier<ClusterSkinEdition> {
  static const String _skinPrefKey = 'rs_active_cluster_skin';

  @override
  ClusterSkinEdition build() {
    _loadSavedSkin();
    return ClusterSkinEdition.sagem2004Phase2;
  }

  Future<void> _loadSavedSkin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedName = prefs.getString(_skinPrefKey);
      if (savedName != null) {
        final match =
            ClusterSkinEdition.values.where((s) => s.name == savedName);
        if (match.isNotEmpty) {
          state = match.first;
        }
      }
    } catch (_) {}
  }

  Future<void> selectSkin(ClusterSkinEdition skin) async {
    state = skin;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_skinPrefKey, skin.name);
    } catch (_) {}
  }
}

final clusterSkinProvider =
    NotifierProvider<ClusterSkinNotifier, ClusterSkinEdition>(
  ClusterSkinNotifier.new,
);

/// Notifier para el Estilo Global de Interfaz (Moderno, R.S. Monitor, Renault LCD).
class CockpitUiStyleNotifier extends Notifier<CockpitUiStyle> {
  static const String _prefStyleKey = 'rs_cockpit_ui_style_v1';

  @override
  CockpitUiStyle build() {
    _loadSavedStyle();
    return CockpitUiStyle.modern;
  }

  Future<void> _loadSavedStyle() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefStyleKey);
      if (raw != null) {
        state = CockpitUiStyle.fromName(raw);
      }
    } catch (_) {}
  }

  Future<void> setStyle(CockpitUiStyle style) async {
    state = style;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefStyleKey, style.name);
    } catch (_) {}
  }

  Future<void> cycleStyle() async {
    const values = CockpitUiStyle.values;
    final next = values[(values.indexOf(state) + 1) % values.length];
    await setStyle(next);
  }
}

final cockpitUiStyleProvider =
    NotifierProvider<CockpitUiStyleNotifier, CockpitUiStyle>(
  CockpitUiStyleNotifier.new,
);

/// Notifier persistente de colores RGB personalizados para **R.S. Monitor** (Oscuro y Claro).
class RsMonitorColorsNotifier extends Notifier<RsMonitorCustomColors> {
  static const String _prefColorsKey = 'rs_monitor_custom_colors_v1';

  @override
  RsMonitorCustomColors build() {
    _loadSaved();
    return RsMonitorCustomColors.defaults;
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefColorsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        state = RsMonitorCustomColors.fromJson(decoded);
      } else if (decoded is Map) {
        state = RsMonitorCustomColors.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
  }

  Future<void> _persist(RsMonitorCustomColors next) async {
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefColorsKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  Future<void> setDarkBg(Color c) => _persist(state.copyWith(darkBg: c));
  Future<void> setDarkInk(Color c) => _persist(state.copyWith(darkInk: c));
  Future<void> setLightBg(Color c) => _persist(state.copyWith(lightBg: c));
  Future<void> setLightInk(Color c) => _persist(state.copyWith(lightInk: c));

  Future<void> applyInvertedFromDark() => _persist(
        state.copyWith(lightBg: state.darkInk, lightInk: state.darkBg),
      );

  Future<void> resetDefaults() => _persist(RsMonitorCustomColors.defaults);
}

final rsMonitorColorsProvider =
    NotifierProvider<RsMonitorColorsNotifier, RsMonitorCustomColors>(
  RsMonitorColorsNotifier.new,
);
