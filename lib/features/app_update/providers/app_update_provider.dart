import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../models/app_update_models.dart';
import '../services/github_update_service.dart';

enum AppUpdateStatus {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  downloaded,
  needsUnknownSourcesPermission,
  installing,
  error,
}

/// Estado inmutable del sistema de actualizaciones in-app desde GitHub Releases.
class AppUpdateState {
  final String installedVersion;
  final AppUpdateStatus status;
  final GitHubReleaseInfo? availableRelease;
  final int downloadedBytes;
  final int totalBytes;
  final String? downloadedApkPath;
  final bool needsUnknownSourcesPermission;
  final bool bannerDismissed;
  final bool hasCheckedOnce;
  final String? errorMessage;

  const AppUpdateState({
    this.installedVersion = '2.12.0',
    this.status = AppUpdateStatus.idle,
    this.availableRelease,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.downloadedApkPath,
    this.needsUnknownSourcesPermission = false,
    this.bannerDismissed = false,
    this.hasCheckedOnce = false,
    this.errorMessage,
  });

  bool get hasUpdateAvailable => availableRelease != null;

  bool get showMainBanner => hasUpdateAvailable && !bannerDismissed;

  double get downloadProgress {
    if (totalBytes <= 0) return 0.0;
    return (downloadedBytes / totalBytes).clamp(0.0, 1.0);
  }

  String get installedDisplayTag {
    final parsed = AppVersion.tryParse(installedVersion);
    return parsed?.displayTag ??
        (installedVersion.isEmpty ? 'v2.12.0' : 'v$installedVersion');
  }

  AppUpdateState copyWith({
    String? installedVersion,
    AppUpdateStatus? status,
    GitHubReleaseInfo? availableRelease,
    bool clearAvailableRelease = false,
    int? downloadedBytes,
    int? totalBytes,
    String? downloadedApkPath,
    bool clearDownloadedApkPath = false,
    bool? needsUnknownSourcesPermission,
    bool? bannerDismissed,
    bool? hasCheckedOnce,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return AppUpdateState(
      installedVersion: installedVersion ?? this.installedVersion,
      status: status ?? this.status,
      availableRelease: clearAvailableRelease
          ? null
          : (availableRelease ?? this.availableRelease),
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedApkPath: clearDownloadedApkPath
          ? null
          : (downloadedApkPath ?? this.downloadedApkPath),
      needsUnknownSourcesPermission:
          needsUnknownSourcesPermission ?? this.needsUnknownSourcesPermission,
      bannerDismissed: bannerDismissed ?? this.bannerDismissed,
      hasCheckedOnce: hasCheckedOnce ?? this.hasCheckedOnce,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final gitHubUpdateServiceProvider = Provider<GitHubUpdateService>((ref) {
  return GitHubUpdateService();
});

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  static const MethodChannel _launcherChannel =
      MethodChannel('com.renaultsport.clio172/launcher');

  bool _silentBootCheckDone = false;
  int _lastReportedProgressBytes = 0;

  GitHubUpdateService get _service => ref.read(gitHubUpdateServiceProvider);

  @override
  AppUpdateState build() {
    Future<void>.microtask(_hydrateInstalledVersion);
    return const AppUpdateState();
  }

  Future<void> _hydrateInstalledVersion() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final version = await _service.getInstalledVersion();
      if (version.isNotEmpty) {
        state = state.copyWith(installedVersion: version);
      }
    } catch (_) {}
  }

  /// Revisión silenciosa una sola vez al iniciar la app (solo en Android).
  Future<void> checkForUpdatesSilentlyOnce() async {
    if (_silentBootCheckDone || kIsWeb || !Platform.isAndroid) return;
    _silentBootCheckDone = true;
    await checkForUpdates(silent: true);
  }

  /// Busca actualizaciones en `/releases/latest`. Si [silent] es `true`, no muestra errores de red al usuario.
  Future<void> checkForUpdates({bool silent = false}) async {
    if (state.status == AppUpdateStatus.checking ||
        state.status == AppUpdateStatus.downloading) {
      return;
    }

    if (!silent) {
      state = state.copyWith(
        status: AppUpdateStatus.checking,
        clearErrorMessage: true,
      );
    }

    try {
      final installed = await _service.getInstalledVersion();
      if (installed.isNotEmpty) {
        state = state.copyWith(installedVersion: installed);
      }
    } catch (_) {}

    if (kIsWeb || !Platform.isAndroid) {
      state = state.copyWith(
        status: AppUpdateStatus.upToDate,
        hasCheckedOnce: true,
        clearAvailableRelease: true,
        clearErrorMessage: true,
      );
      return;
    }

    try {
      final result = await _service.checkForUpdate();
      final release = result.latestRelease;

      if (release == null) {
        state = state.copyWith(
          installedVersion: result.installedVersion.isNotEmpty
              ? result.installedVersion
              : state.installedVersion,
          status: AppUpdateStatus.upToDate,
          clearAvailableRelease: true,
          clearDownloadedApkPath: true,
          needsUnknownSourcesPermission: false,
          hasCheckedOnce: true,
          clearErrorMessage: true,
        );
        return;
      }

      final cachedPath = state.downloadedApkPath;
      final cachedMatches = cachedPath != null &&
          File(cachedPath).existsSync() &&
          File(cachedPath).lengthSync() == release.apkAsset.sizeBytes &&
          cachedPath.endsWith(
            GitHubUpdateService.sanitizeApkFileName(release.apkAsset.name),
          );

      state = state.copyWith(
        installedVersion: result.installedVersion.isNotEmpty
            ? result.installedVersion
            : state.installedVersion,
        status: cachedMatches
            ? AppUpdateStatus.downloaded
            : AppUpdateStatus.available,
        availableRelease: release,
        clearDownloadedApkPath: !cachedMatches,
        downloadedBytes: cachedMatches ? release.apkAsset.sizeBytes : 0,
        totalBytes: release.apkAsset.sizeBytes,
        bannerDismissed: silent ? state.bannerDismissed : false,
        hasCheckedOnce: true,
        clearErrorMessage: true,
      );
    } catch (e) {
      if (silent) {
        state = state.copyWith(hasCheckedOnce: true);
        return;
      }
      state = state.copyWith(
        status: AppUpdateStatus.error,
        hasCheckedOnce: true,
        errorMessage: AppL10n.pickSystem(
          'No se pudo buscar actualizaciones: $e',
          'Could not check for updates: $e',
        ),
      );
    }
  }

  /// Descarga el APK (o reutiliza el ya descargado) y lanza el instalador Android.
  Future<void> downloadAndInstallUpdate() async {
    final release = state.availableRelease;
    if (release == null) return;

    final existingPath = state.downloadedApkPath;
    if (existingPath != null &&
        File(existingPath).existsSync() &&
        File(existingPath).lengthSync() == release.apkAsset.sizeBytes) {
      await installDownloadedApk();
      return;
    }

    _lastReportedProgressBytes = 0;
    state = state.copyWith(
      status: AppUpdateStatus.downloading,
      downloadedBytes: 0,
      totalBytes: release.apkAsset.sizeBytes,
      needsUnknownSourcesPermission: false,
      clearDownloadedApkPath: true,
      clearErrorMessage: true,
    );

    try {
      final downloadedFile = await _service.downloadApk(
        release.apkAsset,
        onProgress: (received, total) {
          if (received == total ||
              received - _lastReportedProgressBytes >= 163840) {
            _lastReportedProgressBytes = received;
            state = state.copyWith(
              downloadedBytes: received,
              totalBytes: total,
            );
          }
        },
      );

      state = state.copyWith(
        status: AppUpdateStatus.downloaded,
        downloadedBytes: release.apkAsset.sizeBytes,
        totalBytes: release.apkAsset.sizeBytes,
        downloadedApkPath: downloadedFile.path,
        clearErrorMessage: true,
      );

      await installDownloadedApk();
    } catch (e) {
      state = state.copyWith(
        status: AppUpdateStatus.error,
        errorMessage: AppL10n.pickSystem(
          'Error al descargar el APK: $e',
          'APK download failed: $e',
        ),
      );
    }
  }

  /// Intenta instalar el APK ya descargado verificando primero el permiso de Android.
  Future<void> installDownloadedApk() async {
    final apkPath = state.downloadedApkPath;
    if (apkPath == null) return;

    state = state.copyWith(
      status: AppUpdateStatus.installing,
      clearErrorMessage: true,
    );

    final result = await _service.installDownloadedApk(apkPath);
    switch (result.status) {
      case ApkInstallStatus.launched:
        state = state.copyWith(
          status: AppUpdateStatus.downloaded,
          needsUnknownSourcesPermission: false,
          clearErrorMessage: true,
        );
      case ApkInstallStatus.needsUnknownSourcesPermission:
        state = state.copyWith(
          status: AppUpdateStatus.needsUnknownSourcesPermission,
          needsUnknownSourcesPermission: true,
          clearErrorMessage: true,
        );
      case ApkInstallStatus.failed:
        state = state.copyWith(
          status: AppUpdateStatus.error,
          errorMessage: result.message ??
              AppL10n.pickSystem(
                'No se pudo iniciar la instalación del APK.',
                'Could not start APK installation.',
              ),
        );
    }
  }

  Future<void> openUnknownSourcesSettings() async {
    await _service.openInstallUnknownAppsSettings();
  }

  /// Al volver desde Ajustes de Android, revalida el permiso manteniendo el APK ya descargado.
  Future<void> refreshInstallPermissionOnResume() async {
    if (!state.needsUnknownSourcesPermission ||
        state.downloadedApkPath == null) {
      return;
    }
    try {
      final allowed = await _service.canRequestPackageInstalls();
      if (allowed) {
        state = state.copyWith(
          needsUnknownSourcesPermission: false,
          status: AppUpdateStatus.downloaded,
          clearErrorMessage: true,
        );
      }
    } catch (_) {}
  }

  Future<void> openReleaseInGitHub() async {
    final target =
        state.availableRelease?.htmlUrl ?? GitHubUpdateService.releasesPageUri;
    try {
      await _launcherChannel.invokeMethod<bool>(
        'openExternalUrl',
        <String, dynamic>{'url': target.toString()},
      );
    } catch (_) {}
  }

  void dismissBanner() {
    state = state.copyWith(bannerDismissed: true);
  }
}

final appUpdateProvider = NotifierProvider<AppUpdateNotifier, AppUpdateState>(
  AppUpdateNotifier.new,
);
