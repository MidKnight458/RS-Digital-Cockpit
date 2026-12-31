import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/launcher/car_launcher_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../android_auto/providers/open_headunit_provider.dart';
import '../../app_update/widgets/app_update_widgets.dart';
import '../../auth_profile/screens/pilot_profile_screen.dart';
import '../../cockpit_dashboard/widgets/cabin_apps_drawer_sheet.dart';
import '../../cockpit_dashboard/widgets/cockpit_modular_cards.dart';
import '../../cockpit_dashboard/widgets/dtc_diagnostic_sheet.dart';
import '../../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../../multimedia/multimedia_hub_screen.dart';
import '../../multimedia/speed_auto_volume_provider.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../../rs_monitor/widgets/rs_retro_widgets.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/providers/vehicle_speed_provider.dart';
import '../../telemetry/services/cabin_audio_alert_service.dart';
import '../../vehicle_garage/providers/vehicle_garage_providers.dart';
import '../models/app_settings_models.dart';
import '../providers/app_settings_provider.dart';

/// Menú unificado **AJUSTES** con submenús agrupados:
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
    final l10n = context.l10n;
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
                                l10n.pick('AJUSTES', 'SETTINGS'),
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
                                              cat.localizedTitle(l10n),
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
                                              cat.localizedSubtitle(l10n),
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
                        tooltip: l10n.pick(
                          'Volver a Ajustes',
                          'Back to Settings',
                        ),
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
                          selectedCategory.localizedTitle(l10n).toUpperCase(),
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
                  l10n.pick('AJUSTES', 'SETTINGS'),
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
                        cat.localizedTitle(l10n),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        cat.localizedSubtitle(l10n),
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
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final themeMode = ref.watch(themeModeProvider);
    final themeNotifier = ref.read(themeModeProvider.notifier);
    final uiStyle = ref.watch(cockpitUiStyleProvider);
    final uiStyleNotifier = ref.read(cockpitUiStyleProvider.notifier);
    final rsColors = ref.watch(rsMonitorColorsProvider);
    final tactileNotifier = ref.read(tactileSoundProvider.notifier);
    final retro = RsRetroPalette.maybeOf(context);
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
                    Icon(Icons.style_rounded, color: primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.pick(
                          'ESTILO DE INTERFAZ (RS MODERNO / R.S. MONITOR)',
                          'INTERFACE STYLE (RS MODERN / R.S. MONITOR)',
                        ),
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: 15,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.pick(
                    'Alterna entre el panel moderno con tacómetro Sagem o la interfaz clásica R.S. Monitor, ambos compatibles con tema Claro, Oscuro y Auto.',
                    'Switch between the modern Sagem dashboard and classic R.S. Monitor interface, both supporting Light, Dark and Auto themes.',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: CockpitUiStyle.values.map((style) {
                    final selected = style == uiStyle;
                    final retro = RsRetroPalette.maybeOf(context);
                    return InkWell(
                      key: ValueKey<String>('ui_style_${style.name}'),
                      onTap: () {
                        tactileNotifier.playTap();
                        uiStyleNotifier.setStyle(style);
                      },
                      borderRadius: retro != null
                          ? BorderRadius.zero
                          : BorderRadius.circular(10),
                      child: Container(
                        width: 230,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: selected
                              ? primary.withValues(alpha: 0.16)
                              : RenaultSportPalette.cardInsetBg(context),
                          borderRadius: retro != null
                              ? BorderRadius.zero
                              : BorderRadius.circular(10),
                          border: Border.all(
                            color: selected
                                ? primary
                                : RenaultSportPalette.cardInsetBorder(context),
                            width: selected ? 2.0 : 1.0,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ...((style == CockpitUiStyle.rsMonitor
                                        ? <Color>[
                                            rsColors.darkBg,
                                            rsColors.darkInk,
                                            rsColors.lightBg,
                                          ]
                                        : style.swatchColors)
                                    .map(
                                  (c) => Container(
                                    width: 14,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: c,
                                      border: Border.all(
                                        color: Colors.black26,
                                        width: 0.5,
                                      ),
                                    ),
                                  ),
                                )),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    style.localizedLabel(l10n),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: primary,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              style.localizedDetail(l10n),
                              style: TextStyle(
                                fontSize: 11,
                                color: RenaultSportPalette.subtleText(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                if (uiStyle == CockpitUiStyle.rsMonitor) ...[
                  const Divider(height: 22),
                  Text(
                    l10n.pick(
                      'COLORES R.S. MONITOR (RGB)',
                      'R.S. MONITOR COLORS (RGB)',
                    ),
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 13.5,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final pair in <(String, Color, Color)>[
                        (
                          l10n.pick('Oscuro', 'Dark'),
                          rsColors.darkBg,
                          rsColors.darkInk,
                        ),
                        (
                          l10n.pick('Claro', 'Light'),
                          rsColors.lightBg,
                          rsColors.lightInk,
                        ),
                      ])
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: pair.$2,
                            borderRadius: retro != null
                                ? BorderRadius.zero
                                : BorderRadius.circular(8),
                            border: Border.all(color: pair.$3, width: 1.5),
                          ),
                          child: Text(
                            '${pair.$1}: ${RsMonitorCustomColors.toHexRgb(pair.$3)}',
                            style: AppTheme.rsMatrixStyle(
                              fontSize: 11,
                              color: pair.$3,
                            ),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: () {
                          tactileNotifier.playTap();
                          showRsMonitorColorCustomizerDialog(context, ref);
                        },
                        icon: const Icon(Icons.palette_outlined, size: 16),
                        label: Text(
                          l10n.pick('PERSONALIZAR RGB', 'CUSTOMIZE RGB'),
                        ),
                      ),
                      if (!rsColors.isDefault)
                        TextButton.icon(
                          onPressed: () {
                            tactileNotifier.playTap();
                            ref
                                .read(rsMonitorColorsProvider.notifier)
                                .resetDefaults();
                          },
                          icon: const Icon(Icons.restart_alt_rounded, size: 16),
                          label: Text(l10n.pick('RESTAURAR', 'RESET')),
                        ),
                    ],
                  ),
                ],
                const Divider(height: 22),
                Text(
                  l10n.pick(
                    'TEMA DE ILUMINACIÓN',
                    'LIGHTING THEME',
                  ),
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 13.5,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      key: const ValueKey<String>('theme_chip_system'),
                      selected: themeMode == ThemeMode.system,
                      showCheckmark: false,
                      avatar: Icon(
                        Icons.brightness_auto_rounded,
                        size: 17,
                        color: retro != null
                            ? (themeMode == ThemeMode.system
                                ? retro.inverseFg
                                : retro.ink)
                            : null,
                      ),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n.pick('Auto (Android)', 'Auto (Android)'),
                            style: retro != null
                                ? TextStyle(
                                    color: themeMode == ThemeMode.system
                                        ? retro.inverseFg
                                        : retro.ink,
                                  )
                                : null,
                          ),
                          if (themeMode == ThemeMode.system) ...[
                            const SizedBox(width: 5),
                            Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: retro != null ? retro.inverseFg : primary,
                            ),
                          ],
                        ],
                      ),
                      selectedColor: retro != null
                          ? retro.inverseBg
                          : primary.withValues(alpha: 0.22),
                      side: BorderSide(
                        color: retro != null
                            ? (themeMode == ThemeMode.system
                                ? retro.ink
                                : retro.line)
                            : (themeMode == ThemeMode.system
                                ? primary
                                : (isDark ? Colors.white24 : Colors.black26)),
                      ),
                      onSelected: (_) =>
                          themeNotifier.setThemeMode(ThemeMode.system),
                    ),
                    ChoiceChip(
                      key: const ValueKey<String>('theme_chip_dark'),
                      selected: themeMode == ThemeMode.dark,
                      showCheckmark: false,
                      avatar: Icon(
                        Icons.nightlight_round,
                        size: 17,
                        color: retro != null
                            ? (themeMode == ThemeMode.dark
                                ? retro.inverseFg
                                : retro.ink)
                            : null,
                      ),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            uiStyle.isRetroRs
                                ? l10n.pick(
                                    'Oscuro (R.S. Monitor)',
                                    'Dark (R.S. Monitor)',
                                  )
                                : l10n.pick(
                                    'Oscuro (Night Stage)',
                                    'Dark (Night Stage)',
                                  ),
                            style: retro != null
                                ? TextStyle(
                                    color: themeMode == ThemeMode.dark
                                        ? retro.inverseFg
                                        : retro.ink,
                                  )
                                : null,
                          ),
                          if (themeMode == ThemeMode.dark) ...[
                            const SizedBox(width: 5),
                            Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: retro != null ? retro.inverseFg : primary,
                            ),
                          ],
                        ],
                      ),
                      selectedColor: retro != null
                          ? retro.inverseBg
                          : primary.withValues(alpha: 0.22),
                      side: BorderSide(
                        color: retro != null
                            ? (themeMode == ThemeMode.dark
                                ? retro.ink
                                : retro.line)
                            : (themeMode == ThemeMode.dark
                                ? primary
                                : (isDark ? Colors.white24 : Colors.black26)),
                      ),
                      onSelected: (_) =>
                          themeNotifier.setThemeMode(ThemeMode.dark),
                    ),
                    ChoiceChip(
                      key: const ValueKey<String>('theme_chip_light'),
                      selected: themeMode == ThemeMode.light,
                      showCheckmark: false,
                      avatar: Icon(
                        Icons.wb_sunny_rounded,
                        size: 17,
                        color: retro != null
                            ? (themeMode == ThemeMode.light
                                ? retro.inverseFg
                                : retro.ink)
                            : null,
                      ),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            uiStyle.isRetroRs
                                ? l10n.pick(
                                    'Claro (R.S. Monitor Naranja)',
                                    'Light (R.S. Monitor Orange)',
                                  )
                                : l10n.pick(
                                    'Claro (Daylight Cup)',
                                    'Light (Daylight Cup)',
                                  ),
                            style: retro != null
                                ? TextStyle(
                                    color: themeMode == ThemeMode.light
                                        ? retro.inverseFg
                                        : retro.ink,
                                  )
                                : null,
                          ),
                          if (themeMode == ThemeMode.light) ...[
                            const SizedBox(width: 5),
                            Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: retro != null ? retro.inverseFg : primary,
                            ),
                          ],
                        ],
                      ),
                      selectedColor: retro != null
                          ? retro.inverseBg
                          : primary.withValues(alpha: 0.22),
                      side: BorderSide(
                        color: retro != null
                            ? (themeMode == ThemeMode.light
                                ? retro.ink
                                : retro.line)
                            : (themeMode == ThemeMode.light
                                ? primary
                                : (isDark ? Colors.white24 : Colors.black26)),
                      ),
                      onSelected: (_) =>
                          themeNotifier.setThemeMode(ThemeMode.light),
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
                Row(
                  children: [
                    Icon(Icons.speed_rounded, color: primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.pick(
                          'RENDIMIENTO Y PANTALLA',
                          'PERFORMANCE & SCREEN',
                        ),
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: 15,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.pick(
                    'Optimizado para pantallas Android con GPUs básicas: elimina desenfoques pesados, limita sombras en tiempo real y reduce la carga gráfica.',
                    'Optimized for low-power automotive GPUs: disables heavy blurs, simplifies shadows and reduces frame overhead.',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Modo Pantalla Automotriz / Rendimiento',
                      'Car Display / Performance Mode',
                    ),
                  ),
                  subtitle: Text(
                    settings.hardwareProfile.isHeadUnit
                        ? l10n.pick(
                            'Recomendado automáticamente para ${settings.hardwareProfile.localizedPlatformName(l10n)}.',
                            'Automatically recommended for ${settings.hardwareProfile.localizedPlatformName(l10n)}.',
                          )
                        : l10n.pick(
                            'Desactiva blurs GPU, suaviza animaciones y prioriza fluidez constante.',
                            'Disables GPU blurs, simplifies animations and prioritizes smooth framerates.',
                          ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.performanceMode,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    notifier.setPerformanceMode(v);
                  },
                ),
                if (settings.performanceMode)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l10n.pick(
                        'Incluye automáticamente: tacómetro a 30 FPS y Mini-Mapa 2D ligero.',
                        'Automatically enables: 30 FPS tachometer cap and lite 2D Mini Map.',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: RenaultSportPalette.shiftGreen(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.pick(
                        'Limitar tacómetro a 30 FPS estables',
                        'Cap tachometer to steady 30 FPS',
                      ),
                    ),
                    subtitle: Text(
                      l10n.pick(
                        'Reduce el consumo de GPU/CPU durante conducción continua.',
                        'Reduces GPU/CPU load during continuous driving.',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: settings.effective30FpsCap,
                    onChanged: (v) {
                      TactileSoundHook.playTap();
                      notifier.setTachometer30FpsCap(v);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.pick(
                        'Mini-Mapa 2D ligero (sin edificios 3D)',
                        'Lite 2D Mini Map (no 3D buildings)',
                      ),
                    ),
                    subtitle: Text(
                      l10n.pick(
                        'Vista plana sin inclinación 3D para evitar tirones al mover el mapa.',
                        'Flat top-down map without 3D tilt to prevent stutter.',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: settings.effectiveMiniMap2dLite,
                    onChanged: (v) {
                      TactileSoundHook.playTap();
                      notifier.setMiniMap2dLite(v);
                    },
                  ),
                ],
                const Divider(height: 20),
                Text(
                  l10n.pick(
                    'Bloqueo de suspensión de pantalla',
                    'Screen wake lock mode',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                RadioGroup<KeepScreenOnMode>(
                  groupValue: settings.keepScreenOnMode,
                  onChanged: (next) {
                    if (next != null) {
                      TactileSoundHook.playTap();
                      notifier.setKeepScreenOnMode(next);
                    }
                  },
                  child: Column(
                    children: KeepScreenOnMode.values.map((mode) {
                      return RadioListTile<KeepScreenOnMode>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          mode.localizedLabel(l10n),
                          style: const TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          mode.localizedDescription(l10n),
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
    final l10n = context.l10n;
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
                  l10n.pick(
                    'CARÁTULAS DEL TACÓMETRO',
                    'TACHOMETER SKINS',
                  ),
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
                    final skinRetro = RsRetroPalette.maybeOf(context);
                    final chipAccent = isDark
                        ? skin.primaryDialColor
                        : (skin == ClusterSkinEdition.clioV6Trophy
                            ? RenaultSportPalette.accentGold(context)
                            : skin.primaryDialColor);
                    return ChoiceChip(
                      key: ValueKey<String>('skin_chip_${skin.name}'),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: skinRetro != null
                          ? skinRetro.inverseBg
                          : chipAccent.withValues(
                              alpha: 0.22,
                            ),
                      side: BorderSide(
                        color: skinRetro != null
                            ? (selected ? skinRetro.ink : skinRetro.line)
                            : (selected
                                ? chipAccent
                                : (isDark ? Colors.white24 : Colors.black26)),
                      ),
                      avatar: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: skinRetro != null
                              ? (selected ? skinRetro.inverseFg : skinRetro.ink)
                              : chipAccent,
                          border: Border.all(
                            color: skinRetro != null
                                ? skinRetro.bg
                                : skin.needleColor,
                            width: 2,
                          ),
                        ),
                      ),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            skin.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: skinRetro != null
                                  ? (selected
                                      ? skinRetro.inverseFg
                                      : skinRetro.ink)
                                  : null,
                            ),
                          ),
                          if (selected) ...[
                            const SizedBox(width: 5),
                            Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: skinRetro != null
                                  ? skinRetro.inverseFg
                                  : chipAccent,
                            ),
                          ],
                        ],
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
                      l10n.pick(
                        'PARÁMETROS DE MOTOR Y SHIFT-LIGHT',
                        'ENGINE & SHIFT-LIGHT PARAMETERS',
                      ),
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 15,
                        color: primary,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: garageNotifier.resetEngineConfigToOem,
                      icon: const Icon(Icons.restore_rounded, size: 16),
                      label: Text(
                        l10n.pick('RESTAURAR OEM F4R', 'RESET OEM F4R'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.pick(
                    'Los ajustes se reflejan de inmediato en las zonas del tacómetro, Shift-Light y alerta de motor frío.',
                    'Changes apply immediately to tachometer zones, Shift-Light and cold protection warning.',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                _SettingsSliderRow(
                  label: l10n.pick(
                    'Motor caliente a partir de',
                    'Warm engine threshold',
                  ),
                  valueLabel: '${config.coldTempThresholdC.round()} °C',
                  value: config.coldTempThresholdC,
                  min: 60,
                  max: 85,
                  divisions: 25,
                  accentColor: RenaultSportPalette.accentGold(context),
                  onChanged: (v) => garageNotifier.updateEngineConfig(
                    config.copyWith(coldTempThresholdC: v.roundToDouble()),
                  ),
                ),
                _SettingsSliderRow(
                  label: l10n.pick(
                    'Límite RPM con motor frío',
                    'Cold engine RPM limit',
                  ),
                  valueLabel: '${config.coldRpmLimit.round()} RPM',
                  value: config.coldRpmLimit,
                  min: 3500,
                  max: 6000,
                  divisions: 25,
                  accentColor: RenaultSportPalette.accentGold(context),
                  onChanged: (v) => garageNotifier.updateEngineConfig(
                    config.copyWith(
                      coldRpmLimit: (v / 100).round() * 100.0,
                    ),
                  ),
                ),
                _SettingsSliderRow(
                  label: l10n.pick(
                    'Entrada de decalador VVT',
                    'VVT cam switch RPM',
                  ),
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
                  label: l10n.pick(
                    'Testigo verde Shift-Light',
                    'Green Shift-Light RPM',
                  ),
                  valueLabel: '${config.shiftLightRpm.round()} RPM',
                  value: config.shiftLightRpm,
                  min: 5500,
                  max: (config.redlineRpm - 250).clamp(5500.0, 7400.0),
                  divisions: (((config.redlineRpm - 250).clamp(5500.0, 7400.0) -
                              5500) /
                          50)
                      .round()
                      .clamp(1, 50),
                  accentColor: RenaultSportPalette.shiftGreen(context),
                  onChanged: (v) => garageNotifier.updateEngineConfig(
                    config.copyWith(
                      shiftLightRpm: (v / 50).round() * 50.0,
                    ),
                  ),
                ),
                _SettingsSliderRow(
                  label: l10n.pick(
                    'Zona roja / Corte de inyección',
                    'Redline / Fuel cut RPM',
                  ),
                  valueLabel: '${config.redlineRpm.round()} RPM',
                  value: config.redlineRpm,
                  min: 6200,
                  max: 7800,
                  divisions: 32,
                  accentColor: Theme.of(context).colorScheme.error,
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
                      l10n.pick(
                        'ALERTAS AUDIBLES EN CABINA',
                        'CABIN AUDIO ALERTS',
                      ),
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
                          label: Text(l10n.pick('PROBAR SHIFT', 'TEST SHIFT')),
                        ),
                        OutlinedButton.icon(
                          onPressed: audioAlertsNotifier.testVoiceAlert,
                          icon: const Icon(
                            Icons.record_voice_over_rounded,
                            size: 16,
                          ),
                          label: Text(l10n.pick('PROBAR VOZ', 'TEST VOICE')),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Alertas audibles en cabina',
                      'Cabin audio alerts',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Tonos sintetizados sin pausar tu música y avisos de voz.',
                      'Synthesized tones without pausing music and voice warnings.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: audioAlerts.enabled,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    audioAlertsNotifier.updateSettings(
                      audioAlerts.copyWith(enabled: v),
                    );
                  },
                ),
                if (audioAlerts.enabled) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.pick(
                        'Shift-Light sonoro progresivo',
                        'Audible Shift-Light tones',
                      ),
                    ),
                    subtitle: Text(
                      l10n.pick(
                        'Tono al entrar en zona de cambio, frío o corte de inyección.',
                        'Beep on cold protection, optimal shift or fuel cut.',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: audioAlerts.shiftBeepEnabled,
                    onChanged: (v) {
                      TactileSoundHook.playTap();
                      audioAlertsNotifier.updateSettings(
                        audioAlerts.copyWith(shiftBeepEnabled: v),
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.pick(
                        'Aviso de voz por sobrecalentamiento',
                        'Overheat voice warning',
                      ),
                    ),
                    value: audioAlerts.overheatVoiceEnabled,
                    onChanged: (v) {
                      TactileSoundHook.playTap();
                      audioAlertsNotifier.updateSettings(
                        audioAlerts.copyWith(overheatVoiceEnabled: v),
                      );
                    },
                  ),
                  if (audioAlerts.overheatVoiceEnabled)
                    _SettingsSliderRow(
                      label: l10n.pick(
                        'Umbral de alerta térmica',
                        'Overheat warning threshold',
                      ),
                      valueLabel:
                          '${audioAlerts.overheatThresholdC.round()} °C',
                      value: audioAlerts.overheatThresholdC,
                      min: 95,
                      max: 112,
                      divisions: 17,
                      accentColor: Theme.of(context).colorScheme.error,
                      onChanged: (v) => audioAlertsNotifier.updateSettings(
                        audioAlerts.copyWith(
                          overheatThresholdC: v.roundToDouble(),
                        ),
                      ),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.pick(
                        'Aviso de voz por voltaje bajo',
                        'Low voltage voice warning',
                      ),
                    ),
                    value: audioAlerts.lowVoltageVoiceEnabled,
                    onChanged: (v) {
                      TactileSoundHook.playTap();
                      audioAlertsNotifier.updateSettings(
                        audioAlerts.copyWith(lowVoltageVoiceEnabled: v),
                      );
                    },
                  ),
                  if (audioAlerts.lowVoltageVoiceEnabled)
                    _SettingsSliderRow(
                      label: l10n.pick(
                        'Umbral de voltaje bajo',
                        'Low voltage threshold',
                      ),
                      valueLabel:
                          '${audioAlerts.lowVoltageThresholdV.toStringAsFixed(1)} V',
                      value: audioAlerts.lowVoltageThresholdV,
                      min: 11.0,
                      max: 12.6,
                      divisions: 16,
                      accentColor: RenaultSportPalette.accentGold(context),
                      onChanged: (v) => audioAlertsNotifier.updateSettings(
                        audioAlerts.copyWith(
                          lowVoltageThresholdV:
                              double.parse(v.toStringAsFixed(1)),
                        ),
                      ),
                    ),
                  _SettingsSliderRow(
                    label: l10n.pick(
                      'Volumen de tonos de cabina',
                      'Cabin alert tone volume',
                    ),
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
    final l10n = context.l10n;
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
                  l10n.pick(
                    'CONEXIÓN OBD-II Y AUTOMATIZACIÓN',
                    'OBD-II CONNECTION & AUTOMATION',
                  ),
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
                  label: Text(l10n.pick('ABRIR PESTAÑA ECU', 'OPEN ECU TAB')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: RenaultSportPalette.cardInsetBg(context),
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
            const SizedBox(height: 10),
            const ObdTransportModeSelector(),
            if (obdAdapter.isUsbTransport) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: RenaultSportPalette.shiftGreen(context)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: RenaultSportPalette.shiftGreen(context)
                        .withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  l10n.pick(
                    'USB Serial activo: la telemetría continúa sin pausas en Multimedia y demás pestañas.',
                    'USB Serial active: telemetry keeps running continuously in Multimedia and all other tabs.',
                  ),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: RenaultSportPalette.shiftGreen(context),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              l10n.pick(
                'El interruptor ECU ON/OFF, Modo Turbo USB/STN, códigos DTC y escáner 21xx están en la pestaña ECU.',
                'ECU ON/OFF toggle, USB/STN Turbo mode, DTC codes and the 21xx scanner live in the ECU tab.',
              ),
              style: TextStyle(
                fontSize: 11.5,
                color: RenaultSportPalette.subtleText(context),
              ),
            ),
            const Divider(height: 20),
            Consumer(
              builder: (context, innerRef, _) {
                final speedMode = innerRef.watch(
                  appSettingsProvider.select((s) => s.speedSourceMode),
                );
                final settingsNotifier = innerRef.read(
                  appSettingsProvider.notifier,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.pick(
                        'FUENTE GLOBAL DE VELOCIDAD',
                        'GLOBAL SPEED SOURCE',
                      ),
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 13,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: SpeedSourceMode.values.map((mode) {
                        final selected = speedMode == mode;
                        return ChoiceChip(
                          key: ValueKey<String>('speed_source_${mode.id}'),
                          label: Text(mode.localizedLabel(l10n)),
                          selected: selected,
                          onSelected: (_) {
                            TactileSoundHook.playTap();
                            settingsNotifier.setSpeedSourceMode(mode);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      speedMode.localizedDescription(l10n),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: RenaultSportPalette.subtleText(context),
                      ),
                    ),
                  ],
                );
              },
            ),
            const Divider(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.pick(
                  'Auto-conectar ELM327 al abrir o reanudar',
                  'Auto-connect ELM327 on launch or resume',
                ),
              ),
              subtitle: Text(
                l10n.pick(
                  'Enlaza automáticamente por USB o Bluetooth al iniciar o volver a la app.',
                  'Automatically connects via USB or Bluetooth on launch/resume.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              value: obdAdapter.autoConnectEnabled,
              onChanged: (v) {
                TactileSoundHook.playTap();
                obdNotifier.setAutoConnectEnabled(v);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.pick(
                  'Auto-guardar sesión en Blackbox al apagar el motor',
                  'Auto-save session to Blackbox on engine off',
                ),
              ),
              subtitle: Text(
                l10n.pick(
                  'Respalda automáticamente tus picos cuando la ECU corta contacto.',
                  'Automatically logs peak stats when ECU ignition turns off.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              value: obdAdapter.autoSaveOnEngineOff,
              onChanged: (v) {
                TactileSoundHook.playTap();
                obdNotifier.setAutoSaveOnEngineOff(v);
              },
            ),
            if (obdAdapter.lastAutoSaveSummary != null) ...[
              const SizedBox(height: 4),
              Text(
                obdAdapter.lastAutoSaveSummary!,
                style: TextStyle(
                  fontSize: 12,
                  color: RenaultSportPalette.shiftGreen(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const Divider(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.pick(
                  'Simulador de telemetría',
                  'Telemetry track simulator',
                ),
              ),
              subtitle: Text(
                l10n.pick(
                  'Permite probar el tacómetro, Shift-Light y mapas sin estar conectado al coche.',
                  'Test tachometer, Shift-Light and maps without being plugged into a car.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              value: isSimulator,
              onChanged: (enabled) {
                TactileSoundHook.playTap();
                obdNotifier.setConnectionMode(
                  enabled
                      ? ObdConnectionMode.trackSimulator
                      : (obdAdapter.isUsbTransport
                          ? ObdConnectionMode.realElm327Usb
                          : ObdConnectionMode.realElm327Bluetooth),
                );
              },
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
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsProvider);
    final settingsNotifier = ref.read(appSettingsProvider.notifier);
    final mediaState = ref.watch(multimediaHubProvider);
    final mediaNotifier = ref.read(multimediaHubProvider.notifier);
    final launcherService = ref.read(carLauncherServiceProvider);
    final tactile = ref.watch(tactileSoundProvider);
    final tactileNotifier = ref.read(tactileSoundProvider.notifier);
    final galaState = ref.watch(speedAutoVolumeProvider);
    final resolvedSpeed = ref.watch(resolvedVehicleSpeedProvider);
    final ohuState = ref.watch(openHeadunitProvider);
    final ohuNotifier = ref.read(openHeadunitProvider.notifier);
    final ohuSettings = settings.openHeadunit;
    final retro = RsRetroPalette.maybeOf(context);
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
                      l10n.pick(
                        'CONTROL DE VOLUMEN Y HARDWARE',
                        'VOLUME CONTROL & HARDWARE',
                      ),
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 15,
                        color: primary,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: settingsNotifier.refreshHardwareProfile,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: Text(l10n.pick('RE-DETECTAR', 'RE-DETECT')),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: RenaultSportPalette.cardInsetBg(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: primary.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hw.localizedPlatformName(l10n),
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
                        '${l10n.pick('Canal', 'Channel')}: ${hw.localizedVolumeBackendName(l10n)} · ${l10n.pick('Paso', 'Step')} ${mediaState.currentStep}/${mediaState.maxStep} · '
                        '${l10n.pick('IMU', 'IMU')}: ${hw.hasAccelerometer ? l10n.pick('Sí', 'Yes') : 'No'}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: RenaultSportPalette.shiftGreen(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Mostrar barra de volumen en Multimedia',
                      'Show volume bar in Multimedia',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Desactívala si ningún modo de volumen es compatible con tu pantalla para dar más espacio al reproductor.',
                      'Disable if no volume mode works on your head unit to give more room to the media player.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.showMultimediaVolumeBar,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setShowMultimediaVolumeBar(v);
                  },
                ),
                if (settings.showMultimediaVolumeBar) ...[
                  const Divider(height: 18),
                  RadioGroup<VolumeControlMode>(
                    groupValue: settings.volumeControlMode,
                    onChanged: (next) {
                      if (next != null) {
                        TactileSoundHook.playTap();
                        settingsNotifier.setVolumeControlMode(next);
                      }
                    },
                    child: Column(
                      children: VolumeControlMode.values.map((mode) {
                        return RadioListTile<VolumeControlMode>(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            mode.localizedLabel(l10n),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            mode.localizedDescription(l10n),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          value: mode,
                        );
                      }).toList(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: settingsNotifier.openSystemVolumePanel,
                  icon: const Icon(Icons.speaker_rounded, size: 18),
                  label: Text(
                    l10n.pick(
                      'ABRIR PANEL DE VOLUMEN',
                      'OPEN VOLUME PANEL',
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
                Row(
                  children: [
                    Icon(Icons.graphic_eq_rounded, color: primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.pick(
                          'MULTIMEDIA, GESTOS Y VOLUMEN AUTOMÁTICO (GALA)',
                          'MULTIMEDIA, GESTURES & AUTO VOLUME (GALA)',
                        ),
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: 15,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  key: const ValueKey<String>('gala_enabled_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Volumen automático por velocidad (GALA)',
                      'Speed-sensitive auto volume (GALA)',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Aumenta gradualmente el volumen al acelerar usando la fuente global OBD-II / GPS.',
                      'Gradually raises volume with speed using the global OBD-II / GPS source.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.speedAutoVolume.enabled,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setSpeedAutoVolume(
                      settings.speedAutoVolume.copyWith(enabled: v),
                    );
                  },
                ),
                if (settings.speedAutoVolume.enabled) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: RenaultSportPalette.cardInsetBg(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${l10n.pick('Fuente global', 'Global source')}: '
                          '${settings.speedSourceMode.localizedLabel(l10n)} · '
                          '${resolvedSpeed.hasSignal ? '${resolvedSpeed.safeSpeedKmh.round()} km/h' : '--'} · '
                          '${l10n.pick('Ajuste', 'Boost')} +${galaState.appliedBoostSteps}',
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: 11.5,
                            color: primary,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => ref
                              .read(selectedSettingsCategoryProvider.notifier)
                              .select(SettingsCategory.obdConnection),
                          icon: const Icon(Icons.speed_rounded, size: 15),
                          label: Text(
                            l10n.pick('CAMBIAR FUENTE', 'CHANGE SOURCE'),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.pick('Sensibilidad', 'Sensitivity'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: SpeedVolumeSensitivity.values.map((sens) {
                      final selected =
                          settings.speedAutoVolume.sensitivity == sens;
                      return ChoiceChip(
                        key: ValueKey<String>('gala_sens_${sens.id}'),
                        label: Text(sens.localizedLabel(l10n)),
                        selected: selected,
                        onSelected: (_) {
                          TactileSoundHook.playTap();
                          settingsNotifier.setSpeedAutoVolume(
                            settings.speedAutoVolume
                                .copyWith(sensitivity: sens),
                          );
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        l10n.pick('Velocidad de inicio', 'Activation speed'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${settings.speedAutoVolume.activationSpeedKmh} km/h',
                        style: AppTheme.telemetryNumericStyle(
                          fontSize: 13,
                          color: primary,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value:
                        settings.speedAutoVolume.activationSpeedKmh.toDouble(),
                    min: 20,
                    max: 80,
                    divisions: 6,
                    onChanged: (v) => settingsNotifier.setSpeedAutoVolume(
                      settings.speedAutoVolume
                          .copyWith(activationSpeedKmh: v.round()),
                    ),
                    onChangeEnd: (_) => TactileSoundHook.playTap(),
                  ),
                ],
                const Divider(height: 18),
                SwitchListTile(
                  key: const ValueKey<String>('multimedia_gestures_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Gestos táctiles en Multimedia',
                      'Touch gestures in Multimedia',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Deslizar izq/der cambia pista, vertical izq brillo, vertical der volumen y doble toque Play/Pausa.',
                      'Swipe left/right skips tracks, vertical left adjusts brightness, vertical right volume, double tap Play/Pause.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.multimediaGesturesEnabled,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setMultimediaGesturesEnabled(v);
                  },
                ),
                SwitchListTile(
                  key: const ValueKey<String>('multimedia_visualizer_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Visualizador de espectro en Multimedia',
                      'Spectrum visualizer in Multimedia',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Barras LCD retro en R.S. Monitor y barras degradadas con peak-hold en RS Modern (sin permiso de micrófono).',
                      'Retro LCD blocks in R.S. Monitor and gradient bars with peak-hold in RS Modern (no microphone permission).',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.multimediaVisualizerEnabled,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setMultimediaVisualizerEnabled(v);
                  },
                ),
                const Divider(height: 18),
                SwitchListTile(
                  key: const ValueKey<String>('multimedia_dsp_visible_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Botón rápido DSP / App en Multimedia',
                      'Quick DSP / App button in Multimedia',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Muestra un acceso configurable en la parte superior del reproductor para abrir tu app de DSP, ecualizador o cualquier aplicación.',
                      'Shows a configurable shortcut at the top of the player to open your DSP, equalizer or any installed app.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: settings.multimediaDspShortcut.visible,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setMultimediaDspShortcutVisible(v);
                  },
                ),
                if (settings.multimediaDspShortcut.visible) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: RenaultSportPalette.cardInsetBg(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.equalizer_rounded,
                              size: 17,
                              color: primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              settings.multimediaDspShortcut.isConfigured
                                  ? (settings.multimediaDspShortcut.appLabel ??
                                      settings
                                          .multimediaDspShortcut.packageName!)
                                  : l10n.pick(
                                      'Sin app asignada',
                                      'No app assigned',
                                    ),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color:
                                    settings.multimediaDspShortcut.isConfigured
                                        ? null
                                        : RenaultSportPalette.subtleText(
                                            context,
                                          ),
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                TactileSoundHook.playTap();
                                final dsp = settings.multimediaDspShortcut;
                                final picked =
                                    await showInstalledAppPickerSheet(
                                  context,
                                  title: l10n.pick(
                                    'BOTÓN RÁPIDO DSP / APP',
                                    'QUICK DSP / APP BUTTON',
                                  ),
                                  currentAppKey:
                                      dsp.isConfigured ? dsp.appKey : null,
                                  allowClear: dsp.isConfigured,
                                  prioritizeAudioApps: true,
                                );
                                if (picked == null) return;
                                if (picked.cleared) {
                                  await settingsNotifier
                                      .clearMultimediaDspShortcutApp();
                                } else if (picked.app != null) {
                                  final app = picked.app!;
                                  await settingsNotifier
                                      .setMultimediaDspShortcutApp(
                                    packageName: app.packageName,
                                    activityName: app.activityName,
                                    appLabel: app.label,
                                  );
                                }
                              },
                              icon: const Icon(Icons.apps_rounded, size: 16),
                              label: Text(
                                settings.multimediaDspShortcut.isConfigured
                                    ? l10n.pick('CAMBIAR', 'CHANGE')
                                    : l10n.pick('ELEGIR APP', 'CHOOSE APP'),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                            if (settings.multimediaDspShortcut.isConfigured)
                              TextButton.icon(
                                onPressed: () {
                                  TactileSoundHook.playTap();
                                  settingsNotifier
                                      .clearMultimediaDspShortcutApp();
                                },
                                icon: const Icon(
                                  Icons.link_off_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  l10n.pick('LIMPIAR', 'CLEAR'),
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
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
                Row(
                  children: [
                    Icon(Icons.touch_app_rounded, color: primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.pick(
                          'SONIDOS TÁCTILES DE BOTONES',
                          'TACTILE BUTTON SOUNDS',
                        ),
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: 15,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.pick(
                    'Feedback acústico LCD sintetizado localmente al presionar botones, controles y deslizar ajustes.',
                    'Locally synthesized LCD acoustic feedback when tapping buttons, controls and releasing sliders.',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: TactileButtonSound.values.map((snd) {
                    final selected = tactile.sound == snd;
                    return InkWell(
                      key: ValueKey<String>('tactile_sound_${snd.id}'),
                      enableFeedback: false,
                      borderRadius: retro != null
                          ? BorderRadius.zero
                          : BorderRadius.circular(8),
                      onTap: () => tactileNotifier.setSound(snd),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? (retro != null
                                  ? retro.inverseBg
                                  : primary.withValues(alpha: 0.22))
                              : (retro != null
                                  ? retro.panel
                                  : RenaultSportPalette.cardInsetBg(context)),
                          borderRadius: retro != null
                              ? BorderRadius.zero
                              : BorderRadius.circular(8),
                          border: Border.all(
                            color: retro != null
                                ? (selected ? retro.ink : retro.line)
                                : (selected
                                    ? primary
                                    : RenaultSportPalette.cardInsetBorder(
                                        context,
                                      )),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (selected) ...[
                              Icon(
                                Icons.check_rounded,
                                size: 15,
                                color:
                                    retro != null ? retro.inverseFg : primary,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Text(
                              snd.localizedLabel(l10n),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: retro != null
                                    ? (selected ? retro.inverseFg : retro.ink)
                                    : (selected ? primary : null),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      l10n.pick('Volumen táctil', 'Button volume'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${tactile.volumePercent}%',
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 13,
                        color: primary,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: tactile.volumePercent.toDouble(),
                  min: 0,
                  max: 100,
                  divisions: 20,
                  onChanged: (v) => tactileNotifier.setVolumePercent(v.round()),
                  onChangeEnd: (v) =>
                      tactileNotifier.preview(tactile.sound, v.round()),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(enableFeedback: false),
                    onPressed: tactile.sound == TactileButtonSound.off ||
                            tactile.volumePercent <= 0
                        ? null
                        : () => tactileNotifier.preview(
                              tactile.sound,
                              tactile.volumePercent,
                            ),
                    icon: const Icon(Icons.volume_up_rounded, size: 17),
                    label: Text(
                      l10n.pick('PROBAR SONIDO', 'PREVIEW SOUND'),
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
                Text(
                  l10n.pick(
                    'CAR LAUNCHER Y LECTOR MULTIMEDIA',
                    'CAR LAUNCHER & MEDIA LISTENER',
                  ),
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
                      label: Text(l10n.pick('APPS FAVORITAS', 'FAVORITE APPS')),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          launcherService.openAndroid17DefaultLauncherSelector,
                      icon: const Icon(Icons.home_rounded, size: 18),
                      label: Text(
                        l10n.pick(
                          'ESTABLECER COMO LAUNCHER',
                          'SET AS LAUNCHER',
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: mediaNotifier.openMediaPermissionSettings,
                      icon: const Icon(Icons.notifications_rounded, size: 18),
                      label: Text(
                        mediaState.hasMediaPermission
                            ? l10n.pick(
                                'LECTOR MULTIMEDIA ACTIVO',
                                'MEDIA LISTENER ACTIVE',
                              )
                            : l10n.pick(
                                'ACTIVAR LECTOR MULTIMEDIA',
                                'ENABLE MEDIA LISTENER',
                              ),
                      ),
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
                Row(
                  children: [
                    Icon(Icons.directions_car_filled_rounded, color: primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'ANDROID AUTO (OPEN HEADUNIT)',
                        style: AppTheme.renaultSportHeaderStyle(
                          fontSize: 15,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  ohuState.isInstalled
                      ? '${l10n.pick('Instalado', 'Installed')}'
                          '${ohuState.installedVersion != null ? ' v${ohuState.installedVersion}' : ''}'
                          ' · ${ohuState.session.phase.localizedLabel(l10n)}'
                      : l10n.pick(
                          'Open Headunit no está instalado en este dispositivo.',
                          'Open Headunit is not installed on this device.',
                        ),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        TactileSoundHook.playTap();
                        if (ohuState.isInstalled) {
                          ref
                              .read(cockpitTabProvider.notifier)
                              .selectTab(CockpitSectionTab.androidAuto);
                        } else {
                          ohuNotifier.openDownloadPage();
                        }
                      },
                      icon: Icon(
                        ohuState.isInstalled
                            ? Icons.open_in_new_rounded
                            : Icons.download_rounded,
                        size: 17,
                      ),
                      label: Text(
                        ohuState.isInstalled
                            ? l10n.pick(
                                'ABRIR PESTAÑA A. AUTO', 'OPEN A. AUTO TAB')
                            : l10n.pick(
                                'DESCARGAR OPEN HEADUNIT',
                                'DOWNLOAD OPEN HEADUNIT',
                              ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        TactileSoundHook.playTap();
                        ohuNotifier.refreshStatus(queryLiveState: true);
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: Text(l10n.pick('COMPROBAR', 'CHECK')),
                    ),
                  ],
                ),
                const Divider(height: 20),
                SwitchListTile(
                  key: const ValueKey<String>('ohu_show_dock_tab_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Mostrar pestaña A. AUTO (Turn-by-Turn)',
                      'Show A. AUTO tab (Turn-by-Turn)',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Vista dedicada con flechas animadas, metros y próxima maniobra desde Open Headunit.',
                      'Dedicated view with animated arrows, distance and next maneuver from Open Headunit.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: ohuSettings.showDockTab,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setOpenHeadunitSettings(
                      ohuSettings.copyWith(showDockTab: v),
                    );
                  },
                ),
                SwitchListTile(
                  key: const ValueKey<String>('ohu_tbt_hud_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Banner superior Turn-by-Turn',
                      'Top Turn-by-Turn banner',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Se oculta automáticamente cuando la pestaña A. AUTO o la tarjeta Turn-by-Turn ya están en pantalla.',
                      'Auto-hides whenever the A. AUTO tab or Turn-by-Turn Cockpit card is already visible.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: ohuSettings.showTurnByTurnHud,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setOpenHeadunitSettings(
                      ohuSettings.copyWith(showTurnByTurnHud: v),
                    );
                  },
                ),
                SwitchListTile(
                  key: const ValueKey<String>('ohu_auto_night_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Sincronizar tema día/noche automáticamente',
                      'Auto-sync day/night theme',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Envía day, night o auto a Open Headunit al cambiar el tema de RS Digital Cockpit.',
                      'Sends day, night or auto to Open Headunit when RS Digital Cockpit theme changes.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: ohuSettings.autoSyncNightMode,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setOpenHeadunitSettings(
                      ohuSettings.copyWith(autoSyncNightMode: v),
                    );
                  },
                ),
                SwitchListTile(
                  key: const ValueKey<String>('ohu_split_default_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Abrir proyección en pantalla dividida por defecto',
                      'Open projection in split screen by default',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Usa FLAG_ACTIVITY_LAUNCH_ADJACENT en pantallas Android compatibles con multi-ventana.',
                      'Uses FLAG_ACTIVITY_LAUNCH_ADJACENT on multi-window capable Android head units.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: ohuSettings.launchSplitScreenByDefault,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setOpenHeadunitSettings(
                      ohuSettings.copyWith(launchSplitScreenByDefault: v),
                    );
                  },
                ),
                SwitchListTile(
                  key: const ValueKey<String>('ohu_media_key_bridge_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Puente de teclas multimedia (ACTION_MEDIA_KEYPRESS)',
                      'Media key bridge (ACTION_MEDIA_KEYPRESS)',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Envía play/pausa/siguiente/anterior directo a Open Headunit cuando no hay MediaController primario.',
                      'Routes play/pause/next/previous directly to Open Headunit when no primary MediaController is active.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: ohuSettings.enableMediaKeyBridge,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setOpenHeadunitSettings(
                      ohuSettings.copyWith(enableMediaKeyBridge: v),
                    );
                    ohuNotifier.setMediaKeyBridgeEnabled(v);
                  },
                ),
                SwitchListTile(
                  key: const ValueKey<String>('ohu_bg_connect_switch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    l10n.pick(
                      'Conectar en segundo plano al iniciar (no_ui)',
                      'Auto-connect in background on launch (no_ui)',
                    ),
                  ),
                  subtitle: Text(
                    l10n.pick(
                      'Enlaza Open Headunit sin abrir la proyección encima del Cockpit para recibir Turn-by-Turn y audio.',
                      'Links Open Headunit silently behind Cockpit to keep Turn-by-Turn and audio active.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: ohuSettings.autoConnectBackground,
                  onChanged: (v) {
                    TactileSoundHook.playTap();
                    settingsNotifier.setOpenHeadunitSettings(
                      ohuSettings.copyWith(autoConnectBackground: v),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: RenaultSportPalette.cardInsetBg(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.smartphone_rounded,
                            size: 17,
                            color: primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            ohuSettings.defaultTargetHost.isNotEmpty
                                ? ohuSettings.defaultTargetHost
                                : l10n.pick(
                                    'Destino opcional: IP / MAC / nombre',
                                    'Optional target: IP / MAC / name',
                                  ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: ohuSettings.defaultTargetHost.isNotEmpty
                                  ? null
                                  : RenaultSportPalette.subtleText(context),
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {
                              TactileSoundHook.playTap();
                              _showOpenHeadunitTargetDialog(
                                context,
                                ref,
                                ohuSettings.defaultTargetHost,
                              );
                            },
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            label: Text(
                              l10n.pick('CONFIGURAR', 'CONFIGURE'),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                          if (ohuState.isInstalled)
                            ElevatedButton.icon(
                              key: const ValueKey<String>(
                                'ohu_bg_connect_now_button',
                              ),
                              onPressed: () {
                                TactileSoundHook.playTap();
                                ohuNotifier.connectInBackground();
                              },
                              icon: const Icon(Icons.bolt_rounded, size: 16),
                              label: Text(
                                l10n.pick(
                                  'CONECTAR EN 2º PLANO',
                                  'CONNECT IN BACKGROUND',
                                ),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                        ],
                      ),
                    ],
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

Future<void> _showOpenHeadunitTargetDialog(
  BuildContext context,
  WidgetRef ref,
  String currentTarget,
) async {
  final l10n = context.l10n;
  final controller = TextEditingController(text: currentTarget);
  final saved = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        l10n.pick('DESTINO DEL TELÉFONO', 'PHONE TARGET'),
        style: AppTheme.renaultSportHeaderStyle(
          fontSize: 16,
          color: Theme.of(ctx).colorScheme.primary,
        ),
      ),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: l10n.pick(
            'IP, MAC Bluetooth o nombre',
            'IP, Bluetooth MAC or name',
          ),
          hintText: '192.168.1.25 / AA:BB:CC:DD:EE:FF',
        ),
      ),
      actions: [
        if (currentTarget.isNotEmpty)
          TextButton(
            onPressed: () {
              TactileSoundHook.playTap();
              Navigator.of(ctx).pop('');
            },
            child: Text(l10n.pick('LIMPIAR', 'CLEAR')),
          ),
        TextButton(
          onPressed: () {
            TactileSoundHook.playTap();
            Navigator.of(ctx).pop();
          },
          child: Text(l10n.pick('CANCELAR', 'CANCEL')),
        ),
        ElevatedButton(
          onPressed: () {
            TactileSoundHook.playTap();
            Navigator.of(ctx).pop(controller.text.trim());
          },
          child: Text(l10n.pick('GUARDAR', 'SAVE')),
        ),
      ],
    ),
  );
  controller.dispose();
  if (saved == null) return;
  final current = ref.read(appSettingsProvider).openHeadunit;
  await ref
      .read(appSettingsProvider.notifier)
      .setOpenHeadunitSettings(current.copyWith(defaultTargetHost: saved));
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
          onChangeEnd: (_) => TactileSoundHook.playTap(),
        ),
      ],
    );
  }
}
