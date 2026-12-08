import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/launcher/car_launcher_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../app_update/widgets/app_update_widgets.dart';
import '../../auth_profile/screens/pilot_profile_screen.dart';
import '../../cockpit_dashboard/widgets/cabin_apps_drawer_sheet.dart';
import '../../cockpit_dashboard/widgets/cockpit_modular_cards.dart';
import '../../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../../multimedia/multimedia_hub_screen.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/cabin_audio_alert_service.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import '../models/app_settings_models.dart';
import '../providers/app_settings_provider.dart';

/// Menú unificado **AJUSTES** con submenús agrupados para evitar saturación visual:
/// - Pantalla ancha: navegación lateral maestro-detalle en 2 columnas.
/// - Pantalla compacta: lista limpia de categorías con navegación a submenú.
class SettingsHubScreen extends ConsumerWidget {
  const SettingsHubScreen({super.key});

  IconData _categoryIcon(SettingsCategory cat) => switch (cat) {
        SettingsCategory.displayPerformance => Icons.display_settings_rounded,
        SettingsCategory.cockpitCards => Icons.dashboard_customize_rounded,
        SettingsCategory.vehicleEngine => Icons.tune_rounded,
        SettingsCategory.obdConnection => Icons.bluetooth_connected_rounded,
        SettingsCategory.audioLauncher => Icons.volume_up_rounded,
        SettingsCategory.accountUpdates => Icons.manage_accounts_rounded,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedCategory = ref.watch(selectedSettingsCategoryProvider);
    final categoryNotifier =
        ref.read(selectedSettingsCategoryProvider.notifier);
    final mobileDetailOpen = ref.watch(settingsMobileDetailOpenProvider);
    final mobileDetailNotifier =
        ref.read(settingsMobileDetailOpenProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 760;

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 290,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.settings_rounded,
                                color: primary,
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'AJUSTES',
                                style: AppTheme.renaultSportHeaderStyle(
                                  fontSize: 16,
                                  color: primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 14),
                        Expanded(
                          child: ListView.separated(
                            itemCount: SettingsCategory.values.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final cat = SettingsCategory.values[index];
                              final selected = cat == selectedCategory;
                              return InkWell(
                                onTap: () => categoryNotifier.select(cat),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? primary.withValues(alpha: 0.16)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: selected
                                          ? primary
                                          : (isDark
                                              ? Colors.white10
                                              : Colors.black12),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _categoryIcon(cat),
                                        size: 20,
                                        color: selected
                                            ? primary
                                            : Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              cat.title,
                                              style: TextStyle(
                                                fontWeight: selected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                fontSize: 13,
                                                color:
                                                    selected ? primary : null,
                                              ),
                                            ),
                                            Text(
                                              cat.subtitle,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: isDark
                                                    ? Colors.white54
                                                    : Colors.black54,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(right: 4, bottom: 12),
                  child: _SettingsCategoryBody(category: selectedCategory),
                ),
              ),
            ],
          );
        }

        // Diseño compacto vertical / angosto
        if (mobileDetailOpen) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Volver a categorías',
                        onPressed: () => mobileDetailNotifier.setOpen(false),
                        icon: Icon(Icons.arrow_back_rounded, color: primary),
                      ),
                      Icon(
                        _categoryIcon(selectedCategory),
                        size: 19,
                        color: primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          selectedCategory.title.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.renaultSportHeaderStyle(
                            fontSize: 14,
                            color: primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _SettingsCategoryBody(category: selectedCategory),
                ),
              ),
            ],
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
                child: Text(
                  'AJUSTES DE CABINA',
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 17,
                    color: primary,
                  ),
                ),
              ),
              ...SettingsCategory.values.map((cat) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: primary.withValues(alpha: 0.14),
                        child: Icon(_categoryIcon(cat), color: primary),
                      ),
                      title: Text(
                        cat.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        cat.subtitle,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        categoryNotifier.select(cat);
                        mobileDetailNotifier.setOpen(true);
                      },
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

class _SettingsCategoryBody extends StatelessWidget {
  final SettingsCategory category;

  const _SettingsCategoryBody({required this.category});

  @override
  Widget build(BuildContext context) {
    return switch (category) {
      SettingsCategory.displayPerformance =>
        const _DisplayPerformanceSettingsSection(),
      SettingsCategory.cockpitCards => const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: CockpitLayoutEditorPanel(),
          ),
        ),
      SettingsCategory.vehicleEngine => const _VehicleEngineSettingsSection(),
      SettingsCategory.obdConnection => const _ObdConnectionSettingsSection(),
      SettingsCategory.audioLauncher => const _AudioLauncherSettingsSection(),
      SettingsCategory.accountUpdates => const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AccountProfileSettingsCard(),
            SizedBox(height: 12),
            SystemNotificationsSettingsCard(),
            SizedBox(height: 12),
            AppUpdatesSettingsCard(),
          ],
        ),
    };
  }
}

class _DisplayPerformanceSettingsSection extends ConsumerWidget {
  const _DisplayPerformanceSettingsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final themeMode = ref.watch(themeModeProvider);
    final themeNotifier = ref.read(themeModeProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.speed_rounded, color: primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'RENDIMIENTO EN PANTALLA AUTOMOTRIZ',
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: 15,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Optimizado para pantallas Android 8/128 con GPUs básicas: elimina desenfoques pesados, limita sombras en tiempo real y reduce la carga gráfica.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Modo Pantalla Automotriz / Rendimiento'),
                  subtitle: Text(
                    settings.hardwareProfile.isHeadUnit
                        ? 'Recomendado automáticamente para ${settings.hardwareProfile.platformDisplayName}.'
                        : 'Desactiva blurs GPU, suaviza animaciones y prioriza fluidez constante.',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.performanceMode,
                  onChanged: notifier.setPerformanceMode,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Limitar tacómetro a 30 FPS estables'),
                  subtitle: Text(
                    settings.performanceMode
                        ? 'Activo automáticamente por el Modo Rendimiento.'
                        : 'Reduce el consumo de GPU/CPU durante conducción continua.',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.effective30FpsCap,
                  onChanged: settings.performanceMode
                      ? null
                      : notifier.setTachometer30FpsCap,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mini-Mapa 2D ligero (sin edificios 3D)'),
                  subtitle: Text(
                    settings.performanceMode
                        ? 'Activo automáticamente por el Modo Rendimiento.'
                        : 'Vista plana sin inclinación 3D para evitar tirones al mover el mapa.',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.effectiveMiniMap2dLite,
                  onChanged: settings.performanceMode
                      ? null
                      : notifier.setMiniMap2dLite,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TEMA Y PANTALLA SIEMPRE ACTIVA',
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 15,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      selected: themeMode == ThemeMode.system,
                      avatar:
                          const Icon(Icons.brightness_auto_rounded, size: 17),
                      label: const Text('Auto (Android)'),
                      selectedColor: primary.withValues(alpha: 0.22),
                      side: BorderSide(
                        color: themeMode == ThemeMode.system
                            ? primary
                            : (isDark ? Colors.white24 : Colors.black26),
                      ),
                      onSelected: (_) =>
                          themeNotifier.setThemeMode(ThemeMode.system),
                    ),
                    ChoiceChip(
                      selected: themeMode == ThemeMode.dark,
                      avatar: const Icon(Icons.nightlight_round, size: 17),
                      label: const Text('Oscuro (Night Stage)'),
                      selectedColor: primary.withValues(alpha: 0.22),
                      side: BorderSide(
                        color: themeMode == ThemeMode.dark
                            ? primary
                            : (isDark ? Colors.white24 : Colors.black26),
                      ),
                      onSelected: (_) =>
                          themeNotifier.setThemeMode(ThemeMode.dark),
                    ),
                    ChoiceChip(
                      selected: themeMode == ThemeMode.light,
                      avatar: const Icon(Icons.wb_sunny_rounded, size: 17),
                      label: const Text('Claro (Daylight Cup)'),
                      selectedColor: primary.withValues(alpha: 0.22),
                      side: BorderSide(
                        color: themeMode == ThemeMode.light
                            ? primary
                            : (isDark ? Colors.white24 : Colors.black26),
                      ),
                      onSelected: (_) =>
                          themeNotifier.setThemeMode(ThemeMode.light),
                    ),
                  ],
                ),
                const Divider(height: 24),
                const Text(
                  'Bloqueo de suspensión de pantalla',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 8),
                RadioGroup<KeepScreenOnMode>(
                  groupValue: settings.keepScreenOnMode,
                  onChanged: (next) {
                    if (next != null) {
                      notifier.setKeepScreenOnMode(next);
                    }
                  },
                  child: Column(
                    children: KeepScreenOnMode.values.map((mode) {
                      return RadioListTile<KeepScreenOnMode>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          mode.label,
                          style: const TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          mode.description,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        value: mode,
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _VehicleEngineSettingsSection extends ConsumerWidget {
  const _VehicleEngineSettingsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeSkin = ref.watch(clusterSkinProvider);
    final garageState = ref.watch(vehicleGarageProvider);
    final garageNotifier = ref.read(vehicleGarageProvider.notifier);
    final config = garageState.engineConfig;
    final audioAlerts = ref.watch(cabinAudioAlertProvider);
    final audioAlertsNotifier = ref.read(cabinAudioAlertProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CARÁTULAS DEL TACÓMETRO',
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 15,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: ClusterSkinEdition.values.map((skin) {
                    final selected = activeSkin == skin;
                    return ChoiceChip(
                      selected: selected,
                      selectedColor: skin.primaryDialColor.withValues(
                        alpha: 0.22,
                      ),
                      side: BorderSide(
                        color: selected
                            ? skin.primaryDialColor
                            : (isDark ? Colors.white24 : Colors.black26),
                      ),
                      avatar: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: skin.primaryDialColor,
                          border: Border.all(
                            color: skin.needleColor,
                            width: 2,
                          ),
                        ),
                      ),
                      label: Text(
                        selected ? '${skin.label} (ACTIVO)' : skin.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      onSelected: (_) => ref
                          .read(clusterSkinProvider.notifier)
                          .selectSkin(skin),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'PARÁMETROS DE MOTOR Y SHIFT-LIGHT',
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 15,
                        color: primary,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: garageNotifier.resetEngineConfigToOem,
                      icon: const Icon(Icons.restore_rounded, size: 16),
                      label: const Text('RESTAURAR OEM F4R'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Los ajustes se reflejan de inmediato en las zonas del tacómetro, Shift-Light y alerta de motor frío.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                _SettingsSliderRow(
                  label: 'Motor caliente a partir de',
                  valueLabel: '${config.coldTempThresholdC.round()} °C',
                  value: config.coldTempThresholdC,
                  min: 60,
                  max: 85,
                  divisions: 25,
                  accentColor: RenaultSportPalette.coldEngineAmber,
                  onChanged: (v) => garageNotifier.updateEngineConfig(
                    config.copyWith(coldTempThresholdC: v.roundToDouble()),
                  ),
                ),
                _SettingsSliderRow(
                  label: 'Límite RPM con motor frío',
                  valueLabel: '${config.coldRpmLimit.round()} RPM',
                  value: config.coldRpmLimit,
                  min: 3500,
                  max: 6000,
                  divisions: 25,
                  accentColor: RenaultSportPalette.coldEngineAmber,
                  onChanged: (v) => garageNotifier.updateEngineConfig(
                    config.copyWith(
                      coldRpmLimit: (v / 100).round() * 100.0,
                    ),
                  ),
                ),
                _SettingsSliderRow(
                  label: 'Entrada de decalador VVT',
                  valueLabel: '${config.vvtActivationRpm.round()} RPM',
                  value: config.vvtActivationRpm,
                  min: 4500,
                  max: 6000,
                  divisions: 30,
                  accentColor: primary,
                  onChanged: (v) => garageNotifier.updateEngineConfig(
                    config.copyWith(
                      vvtActivationRpm: (v / 50).round() * 50.0,
                    ),
                  ),
                ),
                _SettingsSliderRow(
                  label: 'Testigo verde Shift-Light',
                  valueLabel: '${config.shiftLightRpm.round()} RPM',
                  value: config.shiftLightRpm,
                  min: 5500,
                  max: (config.redlineRpm - 250).clamp(5500.0, 7400.0),
                  divisions: (((config.redlineRpm - 250).clamp(5500.0, 7400.0) -
                              5500) /
                          50)
                      .round()
                      .clamp(1, 50),
                  accentColor: RenaultSportPalette.oemShiftGreen,
                  onChanged: (v) => garageNotifier.updateEngineConfig(
                    config.copyWith(
                      shiftLightRpm: (v / 50).round() * 50.0,
                    ),
                  ),
                ),
                _SettingsSliderRow(
                  label: 'Zona roja / Corte de inyección',
                  valueLabel: '${config.redlineRpm.round()} RPM',
                  value: config.redlineRpm,
                  min: 6200,
                  max: 7800,
                  divisions: 32,
                  accentColor: RenaultSportPalette.revLimiterRed,
                  onChanged: (v) => garageNotifier.updateEngineConfig(
                    config.copyWith(
                      redlineRpm: (v / 50).round() * 50.0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'ALERTAS AUDIBLES EN CABINA',
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 15,
                        color: primary,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: audioAlertsNotifier.testShiftBeep,
                          icon: const Icon(Icons.graphic_eq_rounded, size: 16),
                          label: const Text('PROBAR SHIFT'),
                        ),
                        OutlinedButton.icon(
                          onPressed: audioAlertsNotifier.testVoiceAlert,
                          icon: const Icon(
                            Icons.record_voice_over_rounded,
                            size: 16,
                          ),
                          label: const Text('PROBAR VOZ'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Alertas audibles en cabina'),
                  subtitle: const Text(
                    'Tonos sintetizados sin pausar tu música y avisos de voz en español.',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: audioAlerts.enabled,
                  onChanged: (v) => audioAlertsNotifier.updateSettings(
                    audioAlerts.copyWith(enabled: v),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Shift-Light sonoro progresivo'),
                  subtitle: const Text(
                    'Tono al entrar en zona de cambio, frío o corte de inyección.',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: audioAlerts.shiftBeepEnabled,
                  onChanged: audioAlerts.enabled
                      ? (v) => audioAlertsNotifier.updateSettings(
                            audioAlerts.copyWith(shiftBeepEnabled: v),
                          )
                      : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aviso de voz por sobrecalentamiento'),
                  value: audioAlerts.overheatVoiceEnabled,
                  onChanged: audioAlerts.enabled
                      ? (v) => audioAlertsNotifier.updateSettings(
                            audioAlerts.copyWith(overheatVoiceEnabled: v),
                          )
                      : null,
                ),
                if (audioAlerts.overheatVoiceEnabled)
                  _SettingsSliderRow(
                    label: 'Umbral de alerta térmica',
                    valueLabel: '${audioAlerts.overheatThresholdC.round()} °C',
                    value: audioAlerts.overheatThresholdC,
                    min: 95,
                    max: 112,
                    divisions: 17,
                    accentColor: RenaultSportPalette.revLimiterRed,
                    onChanged: (v) => audioAlertsNotifier.updateSettings(
                      audioAlerts.copyWith(
                        overheatThresholdC: v.roundToDouble(),
                      ),
                    ),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aviso de voz por voltaje bajo'),
                  value: audioAlerts.lowVoltageVoiceEnabled,
                  onChanged: audioAlerts.enabled
                      ? (v) => audioAlertsNotifier.updateSettings(
                            audioAlerts.copyWith(lowVoltageVoiceEnabled: v),
                          )
                      : null,
                ),
                if (audioAlerts.lowVoltageVoiceEnabled)
                  _SettingsSliderRow(
                    label: 'Umbral de voltaje bajo',
                    valueLabel:
                        '${audioAlerts.lowVoltageThresholdV.toStringAsFixed(1)} V',
                    value: audioAlerts.lowVoltageThresholdV,
                    min: 11.0,
                    max: 12.6,
                    divisions: 16,
                    accentColor: RenaultSportPalette.coldEngineAmber,
                    onChanged: (v) => audioAlertsNotifier.updateSettings(
                      audioAlerts.copyWith(
                        lowVoltageThresholdV:
                            double.parse(v.toStringAsFixed(1)),
                      ),
                    ),
                  ),
                _SettingsSliderRow(
                  label: 'Volumen de tonos de cabina',
                  valueLabel: '${(audioAlerts.beepVolume * 100).round()}%',
                  value: audioAlerts.beepVolume,
                  min: 0.2,
                  max: 1.0,
                  divisions: 16,
                  accentColor: primary,
                  onChanged: (v) => audioAlertsNotifier.updateSettings(
                    audioAlerts.copyWith(beepVolume: v),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ObdConnectionSettingsSection extends ConsumerWidget {
  const _ObdConnectionSettingsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final obdAdapter = ref.watch(obdConnectionModeProvider);
    final obdNotifier = ref.read(obdConnectionModeProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final isSimulator = obdAdapter.mode == ObdConnectionMode.trackSimulator;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'CONEXIÓN OBD-II Y AUTOMATIZACIÓN',
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 15,
                    color: primary,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => ref
                      .read(cockpitTabProvider.notifier)
                      .selectTab(CockpitSectionTab.ecuDiagnostics),
                  icon: const Icon(Icons.memory_rounded, size: 16),
                  label: const Text('ABRIR PESTAÑA ECU'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: primary.withValues(alpha: 0.35)),
              ),
              child: Text(
                obdAdapter.statusText,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Módulo Bluetooth ECU activo'),
              subtitle: const Text(
                'Apágalo si escuchas música Bluetooth sin usar el adaptador OBD2.',
                style: TextStyle(fontSize: 12),
              ),
              value: obdAdapter.ecuEnabled,
              onChanged: obdNotifier.setEcuEnabled,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-conectar ELM327 al abrir o reanudar'),
              subtitle: const Text(
                'Enlaza automáticamente con tu adaptador Bluetooth al iniciar o volver a la app.',
                style: TextStyle(fontSize: 12),
              ),
              value: obdAdapter.autoConnectEnabled,
              onChanged: obdNotifier.setAutoConnectEnabled,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Auto-guardar sesión en Blackbox al apagar el motor',
              ),
              subtitle: const Text(
                'Respalda automáticamente tus picos cuando la ECU corta contacto.',
                style: TextStyle(fontSize: 12),
              ),
              value: obdAdapter.autoSaveOnEngineOff,
              onChanged: obdNotifier.setAutoSaveOnEngineOff,
            ),
            if (obdAdapter.lastAutoSaveSummary != null) ...[
              const SizedBox(height: 4),
              Text(
                obdAdapter.lastAutoSaveSummary!,
                style: const TextStyle(
                  fontSize: 12,
                  color: RenaultSportPalette.oemShiftGreen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const Divider(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Simulador de telemetría Clio RS 172'),
              subtitle: const Text(
                'Permite probar el tacómetro, Shift-Light y mapas sin estar conectado al coche.',
                style: TextStyle(fontSize: 12),
              ),
              value: isSimulator,
              onChanged: (enabled) => obdNotifier.setConnectionMode(
                enabled
                    ? ObdConnectionMode.trackSimulator
                    : ObdConnectionMode.realElm327Bluetooth,
              ),
            ),
            if (isSimulator)
              OutlinedButton.icon(
                onPressed: obdNotifier.toggleSimulatorEngineWarmth,
                icon: const Icon(Icons.thermostat_rounded, size: 17),
                label: const Text('ALTERNAR MOTOR FRÍO / CALIENTE'),
              ),
          ],
        ),
      ),
    );
  }
}

class _AudioLauncherSettingsSection extends ConsumerWidget {
  const _AudioLauncherSettingsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final settingsNotifier = ref.read(appSettingsProvider.notifier);
    final mediaState = ref.watch(multimediaHubProvider);
    final mediaNotifier = ref.read(multimediaHubProvider.notifier);
    final launcherService = ref.read(carLauncherServiceProvider);
    final hw = settings.hardwareProfile;
    final primary = Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'CONTROL DE VOLUMEN Y HARDWARE',
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 15,
                        color: primary,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: settingsNotifier.refreshHardwareProfile,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('RE-DETECTAR'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: primary.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hw.platformDisplayName,
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: 13,
                          color: primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hw.deviceSummary,
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Flujo fijo Android: ${hw.isVolumeFixed ? 'Sí (MCU/DSP externo)' : 'No (Software Android)'} • '
                        'Paso actual: ${mediaState.currentStep}/${mediaState.maxStep}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      Text(
                        'Acelerómetro: ${hw.hasAccelerometer ? 'Sí' : 'No'} • '
                        'Giroscopio: ${hw.hasGyroscope ? 'Sí' : 'No'}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                RadioGroup<VolumeControlMode>(
                  groupValue: settings.volumeControlMode,
                  onChanged: (next) {
                    if (next != null) {
                      settingsNotifier.setVolumeControlMode(next);
                    }
                  },
                  child: Column(
                    children: VolumeControlMode.values.map((mode) {
                      return RadioListTile<VolumeControlMode>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          mode.label,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          mode.description,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        value: mode,
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => mediaNotifier.adjustVolumeStep(-1),
                      icon: const Icon(Icons.volume_down_rounded, size: 18),
                      label: const Text('BAJAR (-)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => mediaNotifier.adjustVolumeStep(1),
                      icon: const Icon(Icons.volume_up_rounded, size: 18),
                      label: const Text('SUBIR (+)'),
                    ),
                    ElevatedButton.icon(
                      onPressed: settingsNotifier.openSystemVolumePanel,
                      icon: const Icon(Icons.speaker_rounded, size: 18),
                      label: const Text('ABRIR PANEL DE VOLUMEN'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CAR LAUNCHER Y LECTOR MULTIMEDIA',
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 15,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => showCabinAppsDrawerSheet(context),
                      icon: const Icon(Icons.apps_rounded, size: 18),
                      label: const Text('APPS FAVORITAS'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          launcherService.openAndroid17DefaultLauncherSelector,
                      icon: const Icon(Icons.home_rounded, size: 18),
                      label: const Text('ESTABLECER COMO LAUNCHER'),
                    ),
                    OutlinedButton.icon(
                      onPressed: mediaNotifier.openMediaPermissionSettings,
                      icon: const Icon(Icons.notifications_rounded, size: 18),
                      label: Text(
                        mediaState.hasMediaPermission
                            ? 'LECTOR MULTIMEDIA ACTIVO'
                            : 'ACTIVAR LECTOR MULTIMEDIA',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsSliderRow extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final Color accentColor;
  final ValueChanged<double> onChanged;

  const _SettingsSliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.accentColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final safeMax = max <= min ? min + 1 : max;
    final clampedVal = value.clamp(min, safeMax);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            Text(
              valueLabel,
              style: AppTheme.telemetryNumericStyle(
                fontSize: 13,
                color: accentColor,
              ),
            ),
          ],
        ),
        Slider(
          value: clampedVal,
          min: min,
          max: safeMax,
          divisions: divisions,
          activeColor: accentColor,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
