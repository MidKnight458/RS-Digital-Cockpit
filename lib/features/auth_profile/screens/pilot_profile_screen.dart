import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../app_update/widgets/app_update_widgets.dart';
import '../../cloud_sync_fcm/fcm_notification_service.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../providers/auth_profile_providers.dart';
import 'auth_screen.dart';

/// Vista modular de Cuenta, Odómetro, Notificaciones y Actualizaciones.
class PilotProfileScreen extends StatelessWidget {
  const PilotProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AccountProfileSettingsCard(),
              SizedBox(height: 14),
              OdometerMaintenanceCard(),
              SizedBox(height: 14),
              SystemNotificationsSettingsCard(),
              SizedBox(height: 14),
              AppUpdatesSettingsCard(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta de cuenta Firebase opcional y gestión de foto de perfil.
class AccountProfileSettingsCard extends ConsumerWidget {
  const AccountProfileSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final profile = ref.watch(pilotAuthProvider);
    final authNotifier = ref.read(pilotAuthProvider.notifier);
    final formState = ref.watch(authUiFormProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final canEditAvatar = profile?.canEditAvatar ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (profile == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Wrap(
                spacing: 16,
                runSpacing: 14,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: primary.withValues(alpha: 0.16),
                        child: Icon(
                          Icons.cloud_off_rounded,
                          size: 28,
                          color: primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.pick(
                                'MODO LOCAL (SIN CUENTA)',
                                'LOCAL MODE (NO ACCOUNT)',
                              ),
                              style: AppTheme.renaultSportHeaderStyle(
                                fontSize: 16,
                                color: primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              l10n.pick(
                                'Todas las funciones operan 100% offline. Inicia sesión opcionalmente si deseas respaldar Blackbox en Firebase.',
                                'All features run 100% offline. Sign in optionally if you want to back up Blackbox in Firebase.',
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const AuthScreen(launchedFromAccount: true),
                        ),
                      );
                    },
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: Text(
                      l10n.pick(
                        'INICIAR SESIÓN / CREAR CUENTA',
                        'SIGN IN / CREATE ACCOUNT',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Wrap(
                spacing: 20,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: canEditAvatar
                                ? shiftGreen
                                : RenaultSportPalette.accentGold(context),
                            width: 2.5,
                          ),
                        ),
                        child: ClipOval(
                          child: profile.localAvatarPath != null &&
                                  File(profile.localAvatarPath!).existsSync()
                              ? Image.file(
                                  File(profile.localAvatarPath!),
                                  cacheWidth: 184,
                                  cacheHeight: 184,
                                  fit: BoxFit.cover,
                                )
                              : CachedNetworkImage(
                                  imageUrl: profile.avatarUrl,
                                  memCacheWidth: 184,
                                  memCacheHeight: 184,
                                  fit: BoxFit.cover,
                                  placeholder: (_, __) => const Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  errorWidget: (_, __, ___) => Icon(
                                    Icons.person_rounded,
                                    size: 42,
                                    color: primary,
                                  ),
                                ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: canEditAvatar
                              ? shiftGreen
                              : const Color(0xFF334155),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          canEditAvatar
                              ? Icons.camera_alt_rounded
                              : Icons.lock_rounded,
                          size: 15,
                          color: canEditAvatar ? Colors.black : Colors.white,
                        ),
                      ),
                    ],
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.displayName,
                          style: AppTheme.renaultSportHeaderStyle(
                            fontSize: 20,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          profile.email,
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: 13,
                            color: primary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: canEditAvatar
                                  ? authNotifier.pickAndUploadAvatar
                                  : null,
                              icon: Icon(
                                canEditAvatar
                                    ? Icons.photo_camera_rounded
                                    : Icons.lock_outline_rounded,
                                size: 17,
                              ),
                              label: Text(
                                canEditAvatar
                                    ? l10n.pick('CAMBIAR FOTO', 'CHANGE PHOTO')
                                    : l10n.pick(
                                        'FOTO VINCULADA A PROVEEDOR',
                                        'PHOTO LINKED TO PROVIDER',
                                      ),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: authNotifier.signOut,
                              icon: const Icon(Icons.logout_rounded, size: 17),
                              label: Text(
                                l10n.pick('CERRAR SESIÓN', 'SIGN OUT'),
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
        if (formState.feedbackMessage != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              formState.feedbackMessage!,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
        ],
      ],
    );
  }
}

/// Tarjeta reutilizable de Odómetro Automático e Intervalos de Servicio.
class OdometerMaintenanceCard extends ConsumerWidget {
  const OdometerMaintenanceCard({super.key});

  void _showSyncOdometerDialog(
    BuildContext context,
    FcmTopicsNotifier fcmNotifier,
    double currentKm,
  ) {
    final l10n = context.l10n;
    var draftKm = currentKm.round().toString();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.pick('Sincronizar Odómetro', 'Sync Odometer')),
        content: TextFormField(
          initialValue: draftKm,
          keyboardType: TextInputType.number,
          onChanged: (v) => draftKm = v,
          decoration: InputDecoration(
            labelText: l10n.pick(
              'Kilometraje actual del tablero (km)',
              'Current dashboard mileage (km)',
            ),
            suffixText: 'km',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(l10n.pick('CANCELAR', 'CANCEL')),
          ),
          ElevatedButton(
            onPressed: () {
              final parsed = double.tryParse(draftKm.trim());
              if (parsed != null && parsed >= 0) {
                fcmNotifier.updateVehicleOdometerKm(parsed);
              }
              Navigator.of(dialogCtx).pop();
            },
            child: Text(l10n.pick('GUARDAR', 'SAVE')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fcmTopics = ref.watch(fcmTopicsProvider);
    final fcmNotifier = ref.read(fcmTopicsProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.speed_rounded, color: primary),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          l10n.pick(
                            'ODÓMETRO Y SERVICIOS PROGRAMADOS',
                            'ODOMETER & SCHEDULED SERVICES',
                          ),
                          softWrap: true,
                          style: AppTheme.renaultSportHeaderStyle(
                            fontSize: 15,
                            color: primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _showSyncOdometerDialog(
                      context,
                      fcmNotifier,
                      fcmTopics.vehicleOdometerKm,
                    ),
                    icon: const Icon(Icons.edit_rounded, size: 16),
                    label: Text(l10n.pick('AJUSTAR KM', 'SET KM')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: RenaultSportPalette.cardInsetBg(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: primary.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.pick(
                            'KILOMETRAJE DETECTADO (OBD2)',
                            'DETECTED MILEAGE (OBD2)',
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${fcmTopics.vehicleOdometerKm.toStringAsFixed(1)} KM',
                            style: AppTheme.digitalDisplayStyle(
                              fontSize: 26,
                              color: shiftGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: shiftGreen.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: shiftGreen.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          fcmTopics.odometerSource.localizedBadge(l10n),
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: 9.5,
                            color: shiftGreen,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '+${fcmTopics.sessionDistanceKm.toStringAsFixed(2)} km ${l10n.pick('hoy', 'today')}',
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: 12,
                            color: primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _ServiceMileageRow(
              title: l10n.pick(
                'Cambio de Aceite 5W40 Sintético',
                '5W40 Synthetic Oil Change',
              ),
              intervalKm: FcmTopicsState.kOilIntervalKm,
              remainingKm: fcmTopics.kmUntilOilService,
              onMarkDone: () => fcmNotifier.markServiceCompleted('oil'),
            ),
            const SizedBox(height: 10),
            _ServiceMileageRow(
              title: l10n.pick(
                'Bujías NGK PFR6E-10 y Filtros',
                'NGK PFR6E-10 Spark Plugs & Filters',
              ),
              intervalKm: FcmTopicsState.kSparkPlugIntervalKm,
              remainingKm: fcmTopics.kmUntilSparkPlugs,
              onMarkDone: () => fcmNotifier.markServiceCompleted('plugs'),
            ),
            const SizedBox(height: 10),
            _ServiceMileageRow(
              title: l10n.pick(
                'Kit de Distribución + Polea VVT F4R',
                'Timing Belt Kit + VVT Pulley',
              ),
              intervalKm: FcmTopicsState.kTimingBeltIntervalKm,
              remainingKm: fcmTopics.kmUntilTimingBelt,
              onMarkDone: () => fcmNotifier.markServiceCompleted('belt'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta simplificada de notificaciones: solo alertas automáticas por kilometraje.
class SystemNotificationsSettingsCard extends ConsumerWidget {
  const SystemNotificationsSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fcmTopics = ref.watch(fcmTopicsProvider);
    final fcmNotifier = ref.read(fcmTopicsProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;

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
                    'NOTIFICACIONES DEL SISTEMA',
                    'SYSTEM NOTIFICATIONS',
                  ),
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 15,
                    color: primary,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => fcmNotifier.triggerSystemNotification(
                    title: l10n.pick(
                      'MANTENIMIENTO (${fcmTopics.vehicleOdometerKm.round()} KM)',
                      'MAINTENANCE (${fcmTopics.vehicleOdometerKm.round()} KM)',
                    ),
                    body: l10n.pick(
                      'Aceite: ${fcmTopics.kmUntilOilService.round()} km restantes • Distribución: ${fcmTopics.kmUntilTimingBelt.round()} km.',
                      'Oil: ${fcmTopics.kmUntilOilService.round()} km remaining • Timing belt: ${fcmTopics.kmUntilTimingBelt.round()} km.',
                    ),
                    topic: 'clio_rs_maintenance',
                  ),
                  icon: const Icon(
                    Icons.notifications_active_rounded,
                    size: 16,
                  ),
                  label: Text(l10n.pick('PROBAR ALERTA', 'TEST ALERT')),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.pick(
                  'Alertas automáticas por kilometraje',
                  'Automatic mileage alerts',
                ),
              ),
              subtitle: Text(
                l10n.pick(
                  'Notifica automáticamente en Android al acercarse a cada servicio.',
                  'Automatically sends Android notifications as service intervals approach.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              value: fcmTopics.maintenanceSubscribed,
              onChanged: (val) {
                TactileSoundHook.playTap();
                fcmNotifier.toggleTopic(
                  'clio_rs_maintenance',
                  val,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceMileageRow extends StatelessWidget {
  final String title;
  final double intervalKm;
  final double remainingKm;
  final VoidCallback onMarkDone;

  const _ServiceMileageRow({
    required this.title,
    required this.intervalKm,
    required this.remainingKm,
    required this.onMarkDone,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final usedRatio = ((intervalKm - remainingKm) / intervalKm).clamp(0.0, 1.0);
    final isDue = remainingKm <= 0;
    final isSoon = remainingKm > 0 && remainingKm <= 500;
    final retro = RsRetroPalette.maybeOf(context);
    final statusColor = isDue
        ? Theme.of(context).colorScheme.error
        : isSoon
            ? RenaultSportPalette.accentGold(context)
            : RenaultSportPalette.shiftGreen(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RenaultSportPalette.cardInsetBg(context),
        borderRadius:
            retro != null ? BorderRadius.zero : BorderRadius.circular(10),
        border: Border.all(
          color: isDue || isSoon
              ? statusColor
              : RenaultSportPalette.cardInsetBorder(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      isDue
                          ? l10n.pick(
                              'VENCIDO por ${remainingKm.abs().round()} km',
                              'OVERDUE by ${remainingKm.abs().round()} km',
                            )
                          : l10n.pick(
                              'Faltan ${remainingKm.round()} km (cada ${intervalKm.round()} km)',
                              '${remainingKm.round()} km left (every ${intervalKm.round()} km)',
                            ),
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 11,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onMarkDone,
                child: Text(l10n.pick('REGISTRAR HECHO', 'MARK DONE')),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: usedRatio,
              minHeight: 6,
              color: statusColor,
              backgroundColor: RenaultSportPalette.cardInsetBorder(context),
            ),
          ),
        ],
      ),
    );
  }
}
