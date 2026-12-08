import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/app_update_provider.dart';

Future<void> showAppUpdateDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const AppUpdateDialog(),
  );
}

/// Banner descartable en la pantalla principal cuando hay una nueva versión disponible.
class AppUpdateAvailableBanner extends ConsumerWidget {
  const AppUpdateAvailableBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final updateState = ref.watch(appUpdateProvider);
    final release = updateState.availableRelease;
    if (!updateState.showMainBanner || release == null) {
      return const SizedBox.shrink();
    }

    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: primary.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.system_update_rounded, size: 20, color: primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.pick(
                'Nueva versión ${release.version.displayTag} disponible (${release.apkAsset.sizeMb.toStringAsFixed(1)} MB)',
                'New version ${release.version.displayTag} available (${release.apkAsset.sizeMb.toStringAsFixed(1)} MB)',
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              backgroundColor: primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            onPressed: () => showAppUpdateDialog(context),
            child: Text(l10n.pick('ACTUALIZAR', 'UPDATE')),
          ),
          IconButton(
            tooltip: l10n.pick('Descartar aviso', 'Dismiss notice'),
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                ref.read(appUpdateProvider.notifier).dismissBanner(),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

/// Sección de Ajustes en ACCOUNT para ver la versión instalada y buscar actualizaciones.
class AppUpdatesSettingsCard extends ConsumerWidget {
  const AppUpdatesSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(appUpdateProvider);
    final notifier = ref.read(appUpdateProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;

    final isChecking = state.status == AppUpdateStatus.checking;
    final hasUpdate = state.hasUpdateAvailable;
    final release = state.availableRelease;

    String statusSubtitle;
    Color statusColor = Colors.grey;

    switch (state.status) {
      case AppUpdateStatus.checking:
        statusSubtitle = l10n.pick(
          'Consultando GitHub Releases...',
          'Checking GitHub Releases...',
        );
        statusColor = primary;
      case AppUpdateStatus.upToDate:
        statusSubtitle = l10n.pick(
          'Tu aplicación está al día.',
          'Your app is up to date.',
        );
        statusColor = RenaultSportPalette.shiftGreen(context);
      case AppUpdateStatus.available:
      case AppUpdateStatus.downloading:
      case AppUpdateStatus.downloaded:
      case AppUpdateStatus.needsUnknownSourcesPermission:
      case AppUpdateStatus.installing:
        statusSubtitle = release != null
            ? l10n.pick(
                'Actualización ${release.version.displayTag} lista (${release.apkAsset.sizeMb.toStringAsFixed(1)} MB).',
                'Update ${release.version.displayTag} ready (${release.apkAsset.sizeMb.toStringAsFixed(1)} MB).',
              )
            : l10n.pick('Actualización disponible.', 'Update available.');
        statusColor = RenaultSportPalette.accentGold(context);
      case AppUpdateStatus.error:
        statusSubtitle = state.errorMessage ??
            l10n.pick(
              'Error al buscar actualizaciones.',
              'Failed to check for updates.',
            );
        statusColor = RenaultSportPalette.revLimiterRed;
      case AppUpdateStatus.idle:
        statusSubtitle = l10n.pick(
          'Descarga directa desde GitHub Releases.',
          'Direct download from GitHub Releases.',
        );
    }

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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.system_update_rounded, color: primary),
                    const SizedBox(width: 8),
                    Text(
                      l10n.pick('ACTUALIZACIONES DE LA APP', 'APP UPDATES'),
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 15,
                        color: primary,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    l10n.pick(
                      'Instalada: ${state.installedDisplayTag}',
                      'Installed: ${state.installedDisplayTag}',
                    ),
                    style: AppTheme.telemetryNumericStyle(
                      fontSize: 12,
                      color: primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              statusSubtitle,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: statusColor,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      isChecking ? null : () => notifier.checkForUpdates(),
                  icon: isChecking
                      ? SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: primary,
                          ),
                        )
                      : const Icon(Icons.refresh_rounded, size: 17),
                  label: Text(
                    isChecking
                        ? l10n.pick('BUSCANDO...', 'CHECKING...')
                        : l10n.pick(
                            'BUSCAR ACTUALIZACIONES',
                            'CHECK FOR UPDATES',
                          ),
                  ),
                ),
                if (hasUpdate && release != null)
                  ElevatedButton.icon(
                    onPressed: () => showAppUpdateDialog(context),
                    icon: const Icon(Icons.download_rounded, size: 17),
                    label: Text(
                      state.downloadedApkPath != null
                          ? l10n.pick(
                              'INSTALAR ${release.version.displayTag}',
                              'INSTALL ${release.version.displayTag}',
                            )
                          : l10n.pick(
                              'ACTUALIZAR A ${release.version.displayTag}',
                              'UPDATE TO ${release.version.displayTag}',
                            ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Diálogo completo de actualización con notas del release, progreso, permiso Android y enlace GitHub.
class AppUpdateDialog extends ConsumerWidget {
  const AppUpdateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(appUpdateProvider);
    final notifier = ref.read(appUpdateProvider.notifier);
    final release = state.availableRelease;
    final primary = Theme.of(context).colorScheme.primary;

    if (release == null) {
      return AlertDialog(
        title: Text(l10n.pick('Actualizaciones', 'Updates')),
        content: Text(
          l10n.pick(
            'Tu aplicación ya se encuentra en la última versión.',
            'Your app is already on the latest version.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.pick('CERRAR', 'CLOSE')),
          ),
        ],
      );
    }

    final isDownloading = state.status == AppUpdateStatus.downloading;
    final isInstalling = state.status == AppUpdateStatus.installing;
    final hasCachedApk = state.downloadedApkPath != null;
    final downloadedMb = state.downloadedBytes / (1024 * 1024);
    final totalMb =
        (state.totalBytes > 0 ? state.totalBytes : release.apkAsset.sizeBytes) /
            (1024 * 1024);
    final percentText = '${(state.downloadProgress * 100).round()}%';

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.system_update_rounded, color: primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.pick('Actualización disponible', 'Update available'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    label: Text(
                      '${state.installedDisplayTag} → ${release.version.displayTag}',
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 13,
                        color: primary,
                      ),
                    ),
                  ),
                  Chip(
                    label: Text(
                      '${release.apkAsset.sizeMb.toStringAsFixed(1)} MB',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                release.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                constraints: const BoxConstraints(maxHeight: 210),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.grey.withValues(alpha: 0.3),
                  ),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    release.releaseNotes.isEmpty
                        ? l10n.pick(
                            'Sin notas de versión adicionales.',
                            'No additional release notes.',
                          )
                        : release.releaseNotes,
                    style: const TextStyle(fontSize: 12.5, height: 1.35),
                  ),
                ),
              ),
              if (isDownloading) ...[
                const SizedBox(height: 14),
                LinearProgressIndicator(value: state.downloadProgress),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.pick(
                        'Descargando APK... $percentText',
                        'Downloading APK... $percentText',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${downloadedMb.toStringAsFixed(1)} / ${totalMb.toStringAsFixed(1)} MB',
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 11.5,
                        color: primary,
                      ),
                    ),
                  ],
                ),
              ],
              if (state.needsUnknownSourcesPermission) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: RenaultSportPalette.coldEngineAmber
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: RenaultSportPalette.coldEngineAmber,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.pick(
                          'Permiso necesario para instalar',
                          'Install permission required',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: RenaultSportPalette.coldEngineAmber,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.pick(
                          'El APK ya se descargó. Activa "Instalar apps desconocidas" para RS Digital Cockpit y regresa aquí para instalar sin volver a descargar.',
                          'The APK is already downloaded. Enable "Install unknown apps" for RS Digital Cockpit and return here to install without re-downloading.',
                        ),
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: notifier.openUnknownSourcesSettings,
                        icon: const Icon(Icons.settings_rounded, size: 17),
                        label: Text(
                          l10n.pick(
                            'ABRIR PERMISO EN AJUSTES',
                            'OPEN PERMISSION SETTINGS',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (hasCachedApk && !isDownloading) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: RenaultSportPalette.shiftGreen(context)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: RenaultSportPalette.shiftGreen(context),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        color: RenaultSportPalette.shiftGreen(context),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.pick(
                            'APK descargado y verificado. Listo para instalar.',
                            'APK downloaded and verified. Ready to install.',
                          ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (state.status == AppUpdateStatus.error &&
                  state.errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: RenaultSportPalette.revLimiterRed
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: RenaultSportPalette.revLimiterRed,
                    ),
                  ),
                  child: Text(
                    state.errorMessage!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: RenaultSportPalette.revLimiterRed,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: notifier.openReleaseInGitHub,
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(l10n.pick('ABRIR EN GITHUB', 'OPEN IN GITHUB')),
        ),
        TextButton(
          onPressed: isDownloading ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.pick('CERRAR', 'CLOSE')),
        ),
        if (hasCachedApk)
          ElevatedButton.icon(
            onPressed: isInstalling ? null : notifier.installDownloadedApk,
            icon: const Icon(Icons.install_mobile_rounded, size: 17),
            label: Text(
              isInstalling
                  ? l10n.pick('ABRIENDO...', 'OPENING...')
                  : l10n.pick('INSTALAR APK AHORA', 'INSTALL APK NOW'),
            ),
          )
        else
          ElevatedButton.icon(
            onPressed: isDownloading ? null : notifier.downloadAndInstallUpdate,
            icon: Icon(
              state.status == AppUpdateStatus.error
                  ? Icons.refresh_rounded
                  : Icons.download_rounded,
              size: 17,
            ),
            label: Text(
              isDownloading
                  ? l10n.pick('DESCARGANDO...', 'DOWNLOADING...')
                  : state.status == AppUpdateStatus.error
                      ? l10n.pick('REINTENTAR', 'RETRY')
                      : l10n.pick(
                          'DESCARGAR E INSTALAR',
                          'DOWNLOAD & INSTALL',
                        ),
            ),
          ),
      ],
    );
  }
}
