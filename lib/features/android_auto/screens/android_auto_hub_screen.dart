import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../models/open_headunit_models.dart';
import '../providers/open_headunit_provider.dart';

/// Centro de control externo para **Open Headunit** (Android Auto).
class AndroidAutoHubScreen extends ConsumerStatefulWidget {
  const AndroidAutoHubScreen({super.key});

  @override
  ConsumerState<AndroidAutoHubScreen> createState() =>
      _AndroidAutoHubScreenState();
}

class _AndroidAutoHubScreenState extends ConsumerState<AndroidAutoHubScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _editTargetDialog(String currentTarget) async {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context);
    final controller = TextEditingController(text: currentTarget);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l10n.pick('DESTINO DEL TELÉFONO', 'PHONE TARGET'),
          style: retro != null
              ? AppTheme.rsMatrixStyle(fontSize: 15, color: retro.ink)
              : AppTheme.renaultSportHeaderStyle(
                  fontSize: 16,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: retro != null
              ? AppTheme.rsMatrixStyle(fontSize: 12.5, color: retro.ink)
              : null,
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
    if (saved == null || !mounted) return;
    final current = ref.read(appSettingsProvider).openHeadunit;
    await ref
        .read(appSettingsProvider.notifier)
        .setOpenHeadunitSettings(current.copyWith(defaultTargetHost: saved));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context);
    final theme = Theme.of(context);
    final primary = retro?.accent ?? theme.colorScheme.primary;
    final inkColor = retro?.ink ?? theme.colorScheme.onSurface;
    final mutedColor = retro?.muted ?? RenaultSportPalette.subtleText(context);
    final ohu = ref.watch(openHeadunitProvider);
    final notifier = ref.read(openHeadunitProvider.notifier);
    final settings = ref.watch(
      appSettingsProvider.select((s) => s.openHeadunit),
    );
    final themeMode = ref.watch(themeModeProvider);
    final session = ohu.session;
    final nav = ohu.navigation;

    final Color statusColor;
    final String statusText;
    if (!ohu.isInstalled) {
      statusColor = retro?.muted ?? Colors.orangeAccent;
      statusText = l10n.pick('NO INSTALADO', 'NOT INSTALLED');
    } else {
      statusText = session.phase.localizedLabel(l10n);
      statusColor = switch (session.phase) {
        OpenHeadunitSessionPhase.projecting ||
        OpenHeadunitSessionPhase.connected =>
          retro?.ink ?? RenaultSportPalette.shiftGreen(context),
        OpenHeadunitSessionPhase.connecting =>
          retro?.accent ?? RenaultSportPalette.accentGold(context),
        OpenHeadunitSessionPhase.failed =>
          retro?.accent ?? RenaultSportPalette.revLimiterRed,
        OpenHeadunitSessionPhase.disconnected => mutedColor,
      };
    }

    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.only(right: 4, bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Estado de sesión y acciones principales
            _OhuSectionCard(
              retro: retro,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.directions_car_filled_rounded,
                        size: 24,
                        color: retro?.ink ?? primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.pick(
                            'ANDROID AUTO (OPEN HEADUNIT)',
                            'ANDROID AUTO (OPEN HEADUNIT)',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: retro != null
                              ? AppTheme.rsMatrixStyle(
                                  fontSize: 15,
                                  color: retro.ink,
                                )
                              : AppTheme.renaultSportHeaderStyle(
                                  fontSize: 15.5,
                                  color: primary,
                                ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.pick('Actualizar estado', 'Refresh'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          TactileSoundHook.playTap();
                          notifier.refreshStatus(queryLiveState: true);
                        },
                        icon: ohu.isLoading
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: retro?.ink ?? primary,
                                ),
                              )
                            : Icon(
                                Icons.refresh_rounded,
                                color: retro?.ink ?? inkColor,
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _OhuBadge(
                        label: statusText,
                        color: statusColor,
                        retro: retro,
                        filled: ohu.isInstalled && session.isActive,
                      ),
                      if (ohu.isInstalled) ...[
                        _OhuBadge(
                          label: session.transport.localizedLabel(l10n),
                          color: retro?.ink ?? primary,
                          retro: retro,
                        ),
                        if (session.uptimeMs > 0)
                          _OhuBadge(
                            label: session.formattedUptime,
                            color: inkColor,
                            retro: retro,
                          ),
                        if (ohu.installedVersion != null)
                          _OhuBadge(
                            label: 'v${ohu.installedVersion}',
                            color: mutedColor,
                            retro: retro,
                          ),
                      ],
                    ],
                  ),
                  if (session.reason.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${l10n.pick('Motivo', 'Reason')}: ${session.reason}',
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 10.5,
                              color: retro.muted,
                            )
                          : TextStyle(fontSize: 11.5, color: mutedColor),
                    ),
                  ],
                  if (ohu.zlinkDetected) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: retro != null
                            ? retro.bg
                            : RenaultSportPalette.cardInsetBg(context),
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(10),
                        border: Border.all(
                          color: retro?.accent ??
                              RenaultSportPalette.accentGold(context),
                          width: retro != null ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 20,
                            color: retro?.accent ??
                                RenaultSportPalette.accentGold(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.pick(
                                'Se detectó ZLink instalado. Desactiva su inicio automático para evitar conflictos por el enlace Bluetooth/USB con Open Headunit.',
                                'ZLink was detected on this unit. Disable its auto-start so it does not compete with Open Headunit over Bluetooth/USB.',
                              ),
                              style: retro != null
                                  ? AppTheme.rsMatrixStyle(
                                      fontSize: 10.5,
                                      color: retro.ink,
                                    )
                                  : TextStyle(fontSize: 11.5, color: inkColor),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (!ohu.isInstalled) ...[
                    Text(
                      l10n.pick(
                        'RS Digital Cockpit se integra con Open Headunit (app externa gratuita y open source) para proyectar Android Auto, recibir indicaciones Turn-by-Turn, sincronizar tema día/noche y recuperar controles multimedia reales.',
                        'RS Digital Cockpit integrates with Open Headunit (external open-source app) to project Android Auto, receive Turn-by-Turn guidance, sync day/night theme and restore real media controls.',
                      ),
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 11,
                              color: retro.muted,
                            )
                          : TextStyle(fontSize: 12.5, color: mutedColor),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _OhuPrimaryButton(
                          key: const ValueKey<String>('ohu_download_button'),
                          icon: Icons.download_rounded,
                          label: l10n.pick(
                            'DESCARGAR OPEN HEADUNIT',
                            'DOWNLOAD OPEN HEADUNIT',
                          ),
                          retro: retro,
                          primary: primary,
                          onPressed: () {
                            TactileSoundHook.playTap();
                            notifier.openDownloadPage();
                          },
                        ),
                        _OhuSecondaryButton(
                          icon: Icons.refresh_rounded,
                          label: l10n.pick('RECOMPROBAR', 'RECHECK'),
                          retro: retro,
                          primary: primary,
                          onPressed: () {
                            TactileSoundHook.playTap();
                            notifier.refreshStatus(queryLiveState: true);
                          },
                        ),
                      ],
                    ),
                  ] else ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _OhuPrimaryButton(
                          key: const ValueKey<String>(
                            'ohu_raise_or_open_button',
                          ),
                          icon: session.isActive
                              ? Icons.open_in_full_rounded
                              : Icons.launch_rounded,
                          label: session.isActive
                              ? l10n.pick(
                                  'ABRIR PROYECCIÓN',
                                  'OPEN PROJECTION',
                                )
                              : l10n.pick(
                                  'ABRIR OPEN HEADUNIT',
                                  'OPEN HEADUNIT',
                                ),
                          retro: retro,
                          primary: primary,
                          onPressed: () {
                            TactileSoundHook.playTap();
                            notifier.raiseProjection(splitScreen: false);
                          },
                        ),
                        _OhuSecondaryButton(
                          key: const ValueKey<String>('ohu_split_button'),
                          icon: Icons.splitscreen_rounded,
                          label: l10n.pick(
                            'PANTALLA DIVIDIDA',
                            'SPLIT SCREEN',
                          ),
                          retro: retro,
                          primary: primary,
                          onPressed: () {
                            TactileSoundHook.playTap();
                            notifier.raiseProjection(splitScreen: true);
                          },
                        ),
                        if (session.isActive)
                          _OhuSecondaryButton(
                            key: const ValueKey<String>(
                              'ohu_disconnect_button',
                            ),
                            icon: Icons.link_off_rounded,
                            label: l10n.pick('DESCONECTAR', 'DISCONNECT'),
                            retro: retro,
                            primary: retro?.accent ??
                                RenaultSportPalette.revLimiterRed,
                            onPressed: () {
                              TactileSoundHook.playTap();
                              notifier.disconnect();
                            },
                          ),
                      ],
                    ),
                  ],
                  if (ohu.lastFeedback != null &&
                      ohu.lastFeedback!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      ohu.lastFeedback!,
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 10.5,
                              color: retro.ink,
                            )
                          : TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: primary,
                            ),
                    ),
                  ],
                ],
              ),
            ),

            // 2. Conexión rápida y control remoto
            if (ohu.isInstalled) ...[
              const SizedBox(height: 10),
              _OhuSectionCard(
                retro: retro,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.pick(
                        'CONEXIÓN RÁPIDA Y CONTROL REMOTO',
                        'QUICK CONNECT & REMOTE CONTROL',
                      ),
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 13.5,
                              color: retro.ink,
                            )
                          : AppTheme.renaultSportHeaderStyle(
                              fontSize: 14,
                              color: primary,
                            ),
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 700
                            ? 3
                            : (constraints.maxWidth >= 420 ? 2 : 1);
                        const spacing = 8.0;
                        final tileW =
                            (constraints.maxWidth - spacing * (cols - 1)) /
                                cols;

                        final savedTarget = settings.defaultTargetHost;
                        final actions = <Widget>[
                          _OhuActionTile(
                            key: const ValueKey<String>('ohu_wireless_button'),
                            width: tileW,
                            icon: Icons.wifi_rounded,
                            label: l10n.pick(
                              'WI-FI / NATIVE AA',
                              'WI-FI / NATIVE AA',
                            ),
                            retro: retro,
                            primary: primary,
                            onTap: () {
                              TactileSoundHook.playTap();
                              final classified =
                                  classifyOpenHeadunitConnectTarget(
                                savedTarget,
                              );
                              if (classified.containsKey('ip')) {
                                notifier.connect(target: savedTarget);
                              } else if (classified.containsKey('mac') ||
                                  classified.containsKey('device_name')) {
                                notifier.wakePhone(target: savedTarget);
                              } else {
                                notifier.startWireless();
                              }
                            },
                          ),
                          _OhuActionTile(
                            key: const ValueKey<String>('ohu_usb_button'),
                            width: tileW,
                            icon: Icons.usb_rounded,
                            label: l10n.pick('CONECTAR USB', 'CONNECT USB'),
                            retro: retro,
                            primary: primary,
                            onTap: () {
                              TactileSoundHook.playTap();
                              notifier.checkUsb();
                            },
                          ),
                          _OhuActionTile(
                            key: const ValueKey<String>('ohu_self_mode_button'),
                            width: tileW,
                            icon: Icons.phone_android_rounded,
                            label: 'SELF-MODE',
                            retro: retro,
                            primary: primary,
                            onTap: () {
                              TactileSoundHook.playTap();
                              notifier.startSelfMode();
                            },
                          ),
                          _OhuActionTile(
                            key: const ValueKey<String>(
                              'ohu_restart_audio_button',
                            ),
                            width: tileW,
                            icon: Icons.surround_sound_rounded,
                            label: l10n.pick(
                              'REINICIAR AUDIO',
                              'RESTART AUDIO',
                            ),
                            retro: retro,
                            primary: primary,
                            onTap: () {
                              TactileSoundHook.playTap();
                              notifier.restartAudio();
                            },
                          ),
                          _OhuActionTile(
                            key: const ValueKey<String>(
                              'ohu_sync_night_button',
                            ),
                            width: tileW,
                            icon: Icons.brightness_6_rounded,
                            label: l10n.pick(
                              'TEMA DÍA/NOCHE',
                              'SYNC DAY/NIGHT',
                            ),
                            retro: retro,
                            primary: primary,
                            onTap: () {
                              TactileSoundHook.playTap();
                              notifier.syncNightMode(themeMode);
                            },
                          ),
                          _OhuActionTile(
                            key: const ValueKey<String>(
                              'ohu_stop_service_button',
                            ),
                            width: tileW,
                            icon: Icons.power_settings_new_rounded,
                            label: l10n.pick(
                              'DETENER SERVICIO',
                              'STOP SERVICE',
                            ),
                            retro: retro,
                            primary: retro?.accent ??
                                RenaultSportPalette.revLimiterRed,
                            onTap: () {
                              TactileSoundHook.playTap();
                              notifier.stopService();
                            },
                          ),
                        ];

                        return Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: actions,
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: retro != null
                            ? retro.bg
                            : RenaultSportPalette.cardInsetBg(context),
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(10),
                        border: Border.all(
                          color: retro?.line ?? theme.dividerColor,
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
                                color: retro?.ink ?? primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                settings.defaultTargetHost.isNotEmpty
                                    ? settings.defaultTargetHost
                                    : l10n.pick(
                                        'Destino opcional: IP / MAC / nombre',
                                        'Optional target: IP / MAC / name',
                                      ),
                                style: retro != null
                                    ? AppTheme.rsMatrixStyle(
                                        fontSize: 11,
                                        color: settings
                                                .defaultTargetHost.isNotEmpty
                                            ? retro.ink
                                            : retro.muted,
                                      )
                                    : TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: settings
                                                .defaultTargetHost.isNotEmpty
                                            ? inkColor
                                            : mutedColor,
                                      ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _OhuSecondaryButton(
                                icon: Icons.edit_rounded,
                                label: l10n.pick('CONFIGURAR', 'CONFIGURE'),
                                retro: retro,
                                primary: primary,
                                onPressed: () {
                                  TactileSoundHook.playTap();
                                  _editTargetDialog(settings.defaultTargetHost);
                                },
                              ),
                              if (settings.defaultTargetHost.isNotEmpty)
                                _OhuPrimaryButton(
                                  icon: Icons.bolt_rounded,
                                  label: l10n.pick(
                                    'CONECTAR DESTINO',
                                    'CONNECT TARGET',
                                  ),
                                  retro: retro,
                                  primary: primary,
                                  onPressed: () {
                                    TactileSoundHook.playTap();
                                    notifier.connect(
                                      target: settings.defaultTargetHost,
                                    );
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // 3. Navegación Turn-by-Turn & Multimedia
            const SizedBox(height: 10),
            _OhuSectionCard(
              retro: retro,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.alt_route_rounded,
                        size: 20,
                        color: retro?.ink ?? primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.pick(
                            'NAVEGACIÓN TURN-BY-TURN Y MULTIMEDIA',
                            'TURN-BY-TURN NAVIGATION & MULTIMEDIA',
                          ),
                          style: retro != null
                              ? AppTheme.rsMatrixStyle(
                                  fontSize: 13.5,
                                  color: retro.ink,
                                )
                              : AppTheme.renaultSportHeaderStyle(
                                  fontSize: 14,
                                  color: primary,
                                ),
                        ),
                      ),
                      if (nav.hasActiveGuidance)
                        TextButton(
                          onPressed: () {
                            TactileSoundHook.playTap();
                            notifier.clearNavigationGuidance();
                          },
                          child: Text(
                            l10n.pick('LIMPIAR', 'CLEAR'),
                            style: retro != null
                                ? AppTheme.rsMatrixStyle(
                                    fontSize: 11,
                                    color: retro.accent,
                                  )
                                : const TextStyle(fontSize: 11.5),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (nav.hasActiveGuidance) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: retro != null
                            ? retro.bg
                            : RenaultSportPalette.cardInsetBg(context),
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(10),
                        border: Border.all(
                          color: retro?.ink ?? primary.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            nav.maneuverIcon,
                            size: 28,
                            color: retro?.ink ?? primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  <String>[
                                    if (nav.formattedNextDistance.isNotEmpty)
                                      nav.formattedNextDistance,
                                    if (nav.road.isNotEmpty)
                                      nav.road
                                    else if (nav.actionText.isNotEmpty)
                                      nav.actionText,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: retro != null
                                      ? AppTheme.rsMatrixStyle(
                                          fontSize: 13,
                                          color: retro.ink,
                                        )
                                      : TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: inkColor,
                                        ),
                                ),
                                if (nav.destination.isNotEmpty ||
                                    nav.formattedRemainingTime.isNotEmpty ||
                                    nav.formattedTotalDistance.isNotEmpty)
                                  Text(
                                    <String>[
                                      if (nav.destination.isNotEmpty)
                                        nav.destination,
                                      if (nav.formattedRemainingTime.isNotEmpty)
                                        nav.formattedRemainingTime,
                                      if (nav.formattedTotalDistance.isNotEmpty)
                                        nav.formattedTotalDistance,
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: retro != null
                                        ? AppTheme.rsMatrixStyle(
                                            fontSize: 10.5,
                                            color: retro.muted,
                                          )
                                        : TextStyle(
                                            fontSize: 11.5,
                                            color: mutedColor,
                                          ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Text(
                      l10n.pick(
                        'Para recibir maniobras en Cockpit: Open Headunit > Ajustes > Navegación > Compartir navegación con apps > RS Digital Cockpit.',
                        'To receive maneuvers in Cockpit: Open Headunit > Settings > Navigation > Share navigation with apps > RS Digital Cockpit.',
                      ),
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 10.5,
                              color: retro.muted,
                            )
                          : TextStyle(fontSize: 12, color: mutedColor),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        l10n.pick(
                          'Open Headunit publica MediaSessionCompat y acepta teclas multimedia (ACTION_MEDIA_KEYPRESS).',
                          'Open Headunit publishes MediaSessionCompat and accepts media keys (ACTION_MEDIA_KEYPRESS).',
                        ),
                        style: retro != null
                            ? AppTheme.rsMatrixStyle(
                                fontSize: 10.5,
                                color: retro.muted,
                              )
                            : TextStyle(fontSize: 11.5, color: mutedColor),
                      ),
                      _OhuSecondaryButton(
                        icon: Icons.headphones_rounded,
                        label: l10n.pick('IR A MULTIMEDIA', 'OPEN MULTIMEDIA'),
                        retro: retro,
                        primary: primary,
                        onPressed: () {
                          TactileSoundHook.playTap();
                          ref
                              .read(cockpitTabProvider.notifier)
                              .selectTab(CockpitSectionTab.multimediaHub);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OhuSectionCard extends StatelessWidget {
  final RsRetroPalette? retro;
  final Widget child;

  const _OhuSectionCard({
    required this.retro,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (retro != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: retro!.panel,
          border: Border.all(color: retro!.ink, width: 1.8),
        ),
        child: child,
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: child,
      ),
    );
  }
}

class _OhuBadge extends StatelessWidget {
  final String label;
  final Color color;
  final RsRetroPalette? retro;
  final bool filled;

  const _OhuBadge({
    required this.label,
    required this.color,
    required this.retro,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = filled
        ? (retro != null ? retro!.inverseBg : color.withValues(alpha: 0.2))
        : (retro != null ? retro!.bg : color.withValues(alpha: 0.12));
    final fg = filled && retro != null ? retro!.inverseFg : color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius:
            retro != null ? BorderRadius.zero : BorderRadius.circular(16),
        border: Border.all(
          color: retro != null ? retro!.ink : color.withValues(alpha: 0.55),
          width: retro != null ? 1.4 : 1.0,
        ),
      ),
      child: Text(
        label,
        style: retro != null
            ? AppTheme.rsMatrixStyle(fontSize: 10.5, color: fg)
            : AppTheme.telemetryNumericStyle(
                fontSize: 11,
                color: fg,
                fontWeight: FontWeight.w800,
              ),
      ),
    );
  }
}

class _OhuPrimaryButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final RsRetroPalette? retro;
  final Color primary;
  final VoidCallback onPressed;

  const _OhuPrimaryButton({
    super.key,
    required this.icon,
    required this.label,
    required this.retro,
    required this.primary,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: retro != null ? retro!.inverseBg : primary,
        foregroundColor: retro != null
            ? retro!.inverseFg
            : (isDark ? Colors.black : Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(10),
          side: retro != null
              ? BorderSide(color: retro!.ink, width: 1.5)
              : BorderSide.none,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        style: retro != null
            ? AppTheme.rsMatrixStyle(fontSize: 11.5, color: retro!.inverseFg)
            : const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _OhuSecondaryButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final RsRetroPalette? retro;
  final Color primary;
  final VoidCallback onPressed;

  const _OhuSecondaryButton({
    super.key,
    required this.icon,
    required this.label,
    required this.retro,
    required this.primary,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: retro?.ink ?? primary,
        shape: RoundedRectangleBorder(
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(10),
        ),
        side: BorderSide(
          color: retro?.ink ?? primary.withValues(alpha: 0.65),
          width: retro != null ? 1.5 : 1.1,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: Text(
        label,
        style: retro != null
            ? AppTheme.rsMatrixStyle(fontSize: 11, color: retro!.ink)
            : const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _OhuActionTile extends StatelessWidget {
  final double width;
  final IconData icon;
  final String label;
  final RsRetroPalette? retro;
  final Color primary;
  final VoidCallback onTap;

  const _OhuActionTile({
    super.key,
    required this.width,
    required this.icon,
    required this.label,
    required this.retro,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: retro != null
            ? retro!.bg
            : RenaultSportPalette.cardInsetBg(context),
        shape: RoundedRectangleBorder(
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(10),
          side: BorderSide(
            color: retro?.ink ?? primary.withValues(alpha: 0.35),
            width: retro != null ? 1.5 : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 20, color: retro?.ink ?? primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: retro != null
                        ? AppTheme.rsMatrixStyle(
                            fontSize: 11,
                            color: retro!.ink,
                          )
                        : const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
