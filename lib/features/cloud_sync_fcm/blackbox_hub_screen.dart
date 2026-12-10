import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../auth_profile/providers/auth_profile_providers.dart';
import '../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../map_track/map_providers.dart';
import '../telemetry/models/obd_telemetry_frame.dart';
import '../telemetry/providers/telemetry_providers.dart';
import 'blackbox_realtime_service.dart';

/// Pestaña dedicada **BLACKBOX**:
/// Muestra la sesión actual en vivo, sincronización con Firebase e historial completo.
class BlackboxHubScreen extends ConsumerWidget {
  const BlackboxHubScreen({super.key});

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/${dt.year} • $h:$min';
  }

  String _formatLapClock(double seconds) {
    final totalTenths = (seconds * 10).round();
    final mins = totalTenths ~/ 600;
    final secs = (totalTenths % 600) ~/ 10;
    final tenths = totalTenths % 10;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}.$tenths';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sessions = ref.watch(blackboxRealtimeProvider);
    final syncMeta = ref.watch(blackboxSyncMetaProvider);
    final notifier = ref.read(blackboxRealtimeProvider.notifier);
    final stats = ref.watch(telemetrySessionStatsProvider);
    final dtcs = ref.watch(sirius34DtcProvider).valueOrNull ??
        const <Sirius34DtcFault>[];
    final mapState = ref.watch(trackMapTelemetryProvider);
    final pilot = ref.watch(pilotAuthProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final accentGold = RenaultSportPalette.accentGold(context);
    final retro = RsRetroPalette.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final firebaseCount = sessions.where((s) => s.syncedToFirebase).length;
    final localPendingCount = sessions.length - firebaseCount;

    final String syncLabel;
    final Color syncColor;
    final IconData syncIcon;
    if (syncMeta.isSyncing) {
      syncLabel = l10n.pick('SINCRONIZANDO...', 'SYNCING...');
      syncColor = accentGold;
      syncIcon = Icons.sync_rounded;
    } else if (syncMeta.errorMessage != null) {
      syncLabel = l10n.pick('SOLO LOCAL', 'LOCAL ONLY');
      syncColor = accentGold;
      syncIcon = Icons.cloud_off_rounded;
    } else {
      syncLabel = l10n.pick('FIREBASE EN VIVO', 'FIREBASE LIVE');
      syncColor = shiftGreen;
      syncIcon = Icons.cloud_done_rounded;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Cabecera y estado de sincronización Firebase
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.cloud_done_rounded,
                                color: accentGold,
                                size: 26,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'BLACKBOX',
                                      style: AppTheme.renaultSportHeaderStyle(
                                        fontSize: 16,
                                        color: primary,
                                      ),
                                    ),
                                    Text(
                                      pilot != null
                                          ? l10n.pick(
                                              'Cuenta: ${pilot.email} • $firebaseCount en nube / $localPendingCount locales',
                                              'Account: ${pilot.email} • $firebaseCount cloud / $localPendingCount local',
                                            )
                                          : l10n.pick(
                                              'Sin sesión activa ($localPendingCount locales)',
                                              'No active account ($localPendingCount local)',
                                            ),
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: syncColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: syncColor),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(syncIcon, size: 15, color: syncColor),
                                    const SizedBox(width: 6),
                                    Text(
                                      syncLabel,
                                      style: AppTheme.telemetryNumericStyle(
                                        fontSize: 11,
                                        color: syncColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: syncMeta.isSyncing
                                    ? null
                                    : notifier.refreshFromCloud,
                                icon: syncMeta.isSyncing
                                    ? SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: primary,
                                        ),
                                      )
                                    : const Icon(Icons.refresh_rounded,
                                        size: 17),
                                label: Text(l10n.pick('SINCRONIZAR', 'SYNC')),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (syncMeta.lastSyncedAt != null &&
                          syncMeta.errorMessage == null) ...[
                        const SizedBox(height: 8),
                        Text(
                          l10n.pick(
                            'Última sincronización: ${_formatDate(syncMeta.lastSyncedAt!)}',
                            'Last sync: ${_formatDate(syncMeta.lastSyncedAt!)}',
                          ),
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                      if (syncMeta.errorMessage != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: accentGold.withValues(alpha: 0.14),
                            borderRadius: retro != null
                                ? BorderRadius.zero
                                : BorderRadius.circular(10),
                            border: Border.all(
                              color: retro != null
                                  ? retro.ink
                                  : accentGold.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            syncMeta.errorMessage!,
                            style: TextStyle(
                              fontSize: 12,
                              color: retro != null ? retro.ink : accentGold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 2. Sesión actual en vivo (Guardar / Reiniciar picos)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            l10n.pick(
                              'SESIÓN ACTUAL EN VIVO',
                              'CURRENT LIVE SESSION',
                            ),
                            style: AppTheme.renaultSportHeaderStyle(
                              fontSize: 15,
                              color: accentGold,
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => ref
                                    .read(
                                        telemetrySessionStatsProvider.notifier)
                                    .resetSessionStats(),
                                icon: const Icon(
                                  Icons.restart_alt_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  l10n.pick('REINICIAR PICOS', 'RESET PEAKS'),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: notifier.syncCurrentSessionToCloud,
                                icon: const Icon(
                                  Icons.cloud_upload_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  l10n.pick('GUARDAR SESIÓN', 'SAVE SESSION'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          _LiveStatChip(
                            label: 'PEAK RPM',
                            value: '${stats.peakRpm.round()}',
                            color: primary,
                          ),
                          _LiveStatChip(
                            label: l10n.pick('MAX KM/H', 'TOP KM/H'),
                            value: '${stats.maxSpeedKmh}',
                            color: shiftGreen,
                          ),
                          _LiveStatChip(
                            label: l10n.pick('TEMP MÁX', 'MAX TEMP'),
                            value:
                                '${stats.maxCoolantTempC.toStringAsFixed(0)} °C',
                            color: accentGold,
                          ),
                          _LiveStatChip(
                            label: '0-100 KM/H',
                            value: stats.bestZeroToHundredSec != null
                                ? '${stats.bestZeroToHundredSec}s'
                                : '--',
                            color: accentGold,
                          ),
                          _LiveStatChip(
                            label: l10n.pick('MUESTRAS', 'SAMPLES'),
                            value: '${stats.totalSamples}',
                            color: RenaultSportPalette.accentCyan(context),
                          ),
                          _LiveStatChip(
                            label: l10n.pick('FALLAS DTC', 'DTC FAULTS'),
                            value: '${dtcs.length}',
                            color: dtcs.isEmpty
                                ? shiftGreen
                                : Theme.of(context).colorScheme.error,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // 3. Resumen de Laps GPS si existe sesión activa o vueltas completadas
              if (mapState.isLapSessionActive ||
                  mapState.completedLaps.isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.flag_rounded,
                              color: shiftGreen,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${l10n.pick('LAPS GPS', 'GPS LAPS')} • ${mapState.startStreetName.isNotEmpty ? mapState.startStreetName : mapState.currentStreetName}',
                                    style: AppTheme.renaultSportHeaderStyle(
                                      fontSize: 13.5,
                                      color: shiftGreen,
                                    ),
                                  ),
                                  Text(
                                    '${mapState.completedLaps.length} ${l10n.pick('vueltas', 'laps')}'
                                    '${mapState.bestLapSec != null ? ' • ${l10n.pick('Mejor', 'Best')}: ${_formatLapClock(mapState.bestLapSec!)}' : ''}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        OutlinedButton.icon(
                          onPressed: () => ref
                              .read(cockpitTabProvider.notifier)
                              .selectTab(CockpitSectionTab.trackMapGps),
                          icon: const Icon(Icons.map_rounded, size: 16),
                          label: Text(l10n.pick('VER EN TRACK', 'OPEN TRACK')),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // 4. Historial completo de sesiones Blackbox
              Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.pick(
                      'HISTORIAL DE SESIONES (${sessions.length})',
                      'SESSION HISTORY (${sessions.length})',
                    ),
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 15,
                      color: primary,
                    ),
                  ),
                  Text(
                    l10n.pick(
                      'Sincronización multi-dispositivo',
                      'Multi-device synchronization',
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (sessions.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 34,
                    ),
                    child: Center(
                      child: Text(
                        l10n.pick(
                          'Todavía no has guardado sesiones en Blackbox.\nPresiona "GUARDAR SESIÓN" arriba para registrar tus picos.',
                          'No Blackbox sessions saved yet.\nTap "SAVE SESSION" above to store your peak stats.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final useTwoCols = constraints.maxWidth >= 780;
                    final cardWidth = useTwoCols
                        ? (constraints.maxWidth - 12) / 2
                        : constraints.maxWidth;

                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: sessions.map((rec) {
                        return SizedBox(
                          width: cardWidth,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _formatDate(rec.syncedAt),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              AppTheme.renaultSportHeaderStyle(
                                            fontSize: 13.5,
                                            color: primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: (rec.syncedToFirebase
                                                  ? shiftGreen
                                                  : accentGold)
                                              .withValues(alpha: 0.16),
                                          borderRadius: retro != null
                                              ? BorderRadius.zero
                                              : BorderRadius.circular(6),
                                          border: retro != null
                                              ? Border.all(
                                                  color: retro.line,
                                                  width: 1.0,
                                                )
                                              : null,
                                        ),
                                        child: Text(
                                          rec.syncedToFirebase
                                              ? 'FIREBASE OK'
                                              : 'LOCAL',
                                          style: AppTheme.telemetryNumericStyle(
                                            fontSize: 9.5,
                                            color: rec.syncedToFirebase
                                                ? shiftGreen
                                                : accentGold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: l10n.pick(
                                          'Eliminar sesión',
                                          'Delete session',
                                        ),
                                        onPressed: () => notifier
                                            .deleteSession(rec.sessionId),
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 16,
                                    runSpacing: 8,
                                    children: [
                                      _RecordStatColumn(
                                        label: 'PEAK RPM',
                                        value: '${rec.peakRpm.round()}',
                                      ),
                                      _RecordStatColumn(
                                        label: l10n.pick('MAX VEL', 'TOP SPD'),
                                        value: '${rec.maxSpeedKmh} km/h',
                                      ),
                                      _RecordStatColumn(
                                        label:
                                            l10n.pick('TEMP MÁX', 'MAX TEMP'),
                                        value:
                                            '${rec.maxCoolantTempC.toStringAsFixed(0)} °C',
                                      ),
                                      _RecordStatColumn(
                                        label: '0-100 KM/H',
                                        value: rec.zeroToHundredSec != null
                                            ? '${rec.zeroToHundredSec}s'
                                            : '--',
                                      ),
                                      _RecordStatColumn(
                                        label: l10n.pick(
                                          'FALLAS DTC',
                                          'DTC FAULTS',
                                        ),
                                        value: '${rec.dtcCount}',
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveStatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _LiveStatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: retro != null ? retro.bg : color.withValues(alpha: 0.12),
        borderRadius:
            retro != null ? BorderRadius.zero : BorderRadius.circular(10),
        border: Border.all(
          color: retro != null ? retro.ink : color.withValues(alpha: 0.4),
          width: retro != null ? 1.3 : 1.0,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: retro != null
                ? AppTheme.rsMatrixStyle(fontSize: 10, color: retro.muted)
                : const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
          ),
          Text(
            value,
            style: retro != null
                ? AppTheme.rsMatrixStyle(fontSize: 15.5, color: color)
                : AppTheme.telemetryNumericStyle(
                    fontSize: 15,
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
          ),
        ],
      ),
    );
  }
}

class _RecordStatColumn extends StatelessWidget {
  final String label;
  final String value;

  const _RecordStatColumn({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: retro != null
              ? AppTheme.rsMatrixStyle(fontSize: 9.5, color: retro.muted)
              : const TextStyle(fontSize: 9),
        ),
        Text(
          value,
          style: retro != null
              ? AppTheme.rsMatrixStyle(fontSize: 13.5, color: retro.ink)
              : AppTheme.telemetryNumericStyle(
                  fontSize: 13.5,
                  color: RenaultSportPalette.shiftGreen(context),
                ),
        ),
      ],
    );
  }
}
