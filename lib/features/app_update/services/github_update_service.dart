import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../models/app_update_models.dart';

typedef UpdateDownloadProgressCallback = void Function(
  int receivedBytes,
  int totalBytes,
);

/// Servicio de actualizaciones in-app desde GitHub Releases para Android.
class GitHubUpdateService {
  static const String owner = 'MidKnight458';
  static const String repo = 'RS-Digital-Cockpit';
  static const String packageId = 'com.rs.digital.cockpit';
  static const String appName = 'RS Digital Cockpit';
  static const String userAgent =
      'RS-Digital-Cockpit-Android-Updater/1.0 (+https://github.com/MidKnight458/RS-Digital-Cockpit)';
  static const String updatesSubdirName = 'app_updates';
  static const int maxRedirects = 5;
  static const int maxApkSizeBytes = 250 * 1024 * 1024;
  static const String _apkMimeType = 'application/vnd.android.package-archive';
  static const MethodChannel _appUpdateChannel =
      MethodChannel('$packageId/app_update');

  static final Uri defaultLatestReleaseUri = Uri.parse(
    'https://api.github.com/repos/$owner/$repo/releases/latest',
  );
  static final Uri releasesPageUri = Uri.parse(
    'https://github.com/$owner/$repo/releases',
  );

  final Uri latestReleaseEndpoint;
  final bool allowLoopbackHttpForTesting;
  final Future<Directory> Function() _tempDirectoryProvider;
  final Future<String> Function() _installedVersionReader;
  final Future<bool> Function() _canRequestInstallsChecker;
  final Future<bool> Function() _openUnknownSourcesLauncher;
  final Future<OpenResult> Function(String filePath) _openApkFile;
  final HttpClient Function() _httpClientFactory;

  GitHubUpdateService({
    Uri? latestReleaseEndpoint,
    this.allowLoopbackHttpForTesting = false,
    Future<Directory> Function()? tempDirectoryProvider,
    Future<String> Function()? installedVersionReader,
    Future<bool> Function()? canRequestInstallsChecker,
    Future<bool> Function()? openUnknownSourcesLauncher,
    Future<OpenResult> Function(String filePath)? openApkFile,
    HttpClient Function()? httpClientFactory,
  })  : latestReleaseEndpoint =
            latestReleaseEndpoint ?? defaultLatestReleaseUri,
        _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
        _installedVersionReader =
            installedVersionReader ?? _defaultReadInstalledVersion,
        _canRequestInstallsChecker =
            canRequestInstallsChecker ?? _defaultCanRequestPackageInstalls,
        _openUnknownSourcesLauncher =
            openUnknownSourcesLauncher ?? _defaultOpenUnknownAppsSettings,
        _openApkFile = openApkFile ?? _defaultOpenApkFile,
        _httpClientFactory = httpClientFactory ?? _defaultHttpClientFactory;

  static Future<String> _defaultReadInstalledVersion() async {
    final version =
        await _appUpdateChannel.invokeMethod<String>('getInstalledVersion');
    return (version ?? '').trim();
  }

  static Future<bool> _defaultCanRequestPackageInstalls() async {
    final allowed =
        await _appUpdateChannel.invokeMethod<bool>('canRequestPackageInstalls');
    return allowed ?? false;
  }

  static Future<bool> _defaultOpenUnknownAppsSettings() async {
    final opened = await _appUpdateChannel
        .invokeMethod<bool>('openInstallUnknownAppsSettings');
    return opened ?? false;
  }

  static Future<OpenResult> _defaultOpenApkFile(String filePath) {
    return OpenFilex.open(filePath, type: _apkMimeType);
  }

  static HttpClient _defaultHttpClientFactory() {
    return HttpClient()..connectionTimeout = const Duration(seconds: 15);
  }

  /// Lista blanca estricta HTTPS para GitHub y sus hosts de descarga de assets.
  static bool isAllowedGitHubUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https') return false;
    if (uri.userInfo.isNotEmpty) return false;
    if (uri.hasPort && uri.port != 443) return false;

    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    if (host == 'github.com' || host == 'api.github.com') {
      return true;
    }

    const wildcardSuffix = '.githubusercontent.com';
    if (host.endsWith(wildcardSuffix) &&
        host.length > wildcardSuffix.length &&
        !host.startsWith('.') &&
        !host.contains('..')) {
      return true;
    }
    return false;
  }

  bool _isAllowedRequestUri(Uri uri) {
    if (isAllowedGitHubUri(uri)) return true;
    if (allowLoopbackHttpForTesting &&
        uri.scheme.toLowerCase() == 'http' &&
        uri.userInfo.isEmpty &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost')) {
      return true;
    }
    return false;
  }

  /// Sanitiza el nombre de archivo del asset para evitar path traversal y caracteres inválidos.
  static String sanitizeApkFileName(String rawName) {
    final normalized = rawName.replaceAll('\\', '/');
    final baseName = normalized.split('/').last.trim();
    var cleaned = baseName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    cleaned = cleaned.replaceFirst(RegExp(r'^\.+'), '');
    if (cleaned.isEmpty || cleaned == '.apk') {
      return 'rs-digital-cockpit-update.apk';
    }
    if (!cleaned.toLowerCase().endsWith('.apk')) {
      cleaned = '$cleaned.apk';
    }
    return cleaned;
  }

  Future<String> getInstalledVersion() => _installedVersionReader();

  Future<bool> canRequestPackageInstalls() => _canRequestInstallsChecker();

  Future<bool> openInstallUnknownAppsSettings() =>
      _openUnknownSourcesLauncher();

  /// Consulta `/releases/latest` y compara con la versión instalada.
  Future<UpdateCheckResult> checkForUpdate() async {
    final installedRaw = await getInstalledVersion();
    final installedParsed = AppVersion.tryParse(installedRaw);
    if (installedParsed == null) {
      throw AppUpdateException(
        'No se pudo interpretar la versión instalada: "$installedRaw".',
      );
    }

    final release = await fetchLatestRelease();
    if (release == null || release.version <= installedParsed) {
      return UpdateCheckResult(
        installedVersion: installedRaw,
        latestRelease: null,
      );
    }

    return UpdateCheckResult(
      installedVersion: installedRaw,
      latestRelease: release,
    );
  }

  /// Obtiene y valida la última release estable desde GitHub API.
  Future<GitHubReleaseInfo?> fetchLatestRelease() async {
    final client = _httpClientFactory();
    try {
      final response = await _getWithValidatedRedirects(
        client,
        latestReleaseEndpoint,
        headers: const <String, String>{
          HttpHeaders.acceptHeader: 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      );

      if (response.statusCode == HttpStatus.notFound) {
        await response.drain<void>();
        return null;
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw AppUpdateException(
          'GitHub API respondió con estado HTTP ${response.statusCode}.',
        );
      }

      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const AppUpdateException(
          'Respuesta inesperada de GitHub Releases (se esperaba objeto JSON).',
        );
      }
      return parseLatestReleaseMap(Map<String, dynamic>.from(decoded));
    } finally {
      client.close(force: true);
    }
  }

  /// Parsea una respuesta JSON de `/releases/latest`, ignorando `draft` y `prerelease`.
  GitHubReleaseInfo? parseLatestReleaseMap(Map<String, dynamic> json) {
    final isDraft = json['draft'] == true;
    final isPrerelease = json['prerelease'] == true;
    if (isDraft || isPrerelease) {
      return null;
    }

    final tagName = (json['tag_name'] as String? ?? '').trim();
    final parsedVersion = AppVersion.tryParse(tagName);
    if (parsedVersion == null) {
      return null;
    }

    final htmlUrlRaw = (json['html_url'] as String? ?? '').trim();
    final parsedHtmlUri = Uri.tryParse(htmlUrlRaw);
    final safeHtmlUri =
        parsedHtmlUri != null && _isAllowedRequestUri(parsedHtmlUri)
            ? parsedHtmlUri
            : releasesPageUri;

    final rawAssets = json['assets'];
    if (rawAssets is! List) {
      return null;
    }

    GitHubReleaseAsset? apkAsset;
    for (final item in rawAssets) {
      if (item is! Map) continue;
      final assetMap = Map<String, dynamic>.from(item);
      final name = (assetMap['name'] as String? ?? '').trim();
      final state = (assetMap['state'] as String? ?? 'uploaded').toLowerCase();
      final size = (assetMap['size'] as num?)?.toInt() ?? 0;
      final downloadRaw =
          (assetMap['browser_download_url'] as String? ?? '').trim();
      final downloadUri = Uri.tryParse(downloadRaw);

      if (!name.toLowerCase().endsWith('.apk')) continue;
      if (state != 'uploaded') continue;
      if (size <= 0 || size > maxApkSizeBytes) continue;
      if (downloadUri == null || !_isAllowedRequestUri(downloadUri)) {
        continue;
      }

      apkAsset = GitHubReleaseAsset(
        name: name,
        downloadUrl: downloadUri,
        sizeBytes: size,
      );
      break;
    }

    if (apkAsset == null) {
      return null;
    }

    final title = (json['name'] as String? ?? '').trim();
    final notes = (json['body'] as String? ?? '').trim();
    final publishedRaw = json['published_at'] as String?;

    return GitHubReleaseInfo(
      tagName: tagName,
      version: parsedVersion,
      title: title.isEmpty ? parsedVersion.displayTag : title,
      releaseNotes: notes,
      htmlUrl: safeHtmlUri,
      publishedAt:
          publishedRaw != null ? DateTime.tryParse(publishedRaw) : null,
      apkAsset: apkAsset,
    );
  }

  /// Descarga el APK de forma segura en `<tempDir>/app_updates/` usando escritura atómica `.part`.
  Future<File> downloadApk(
    GitHubReleaseAsset asset, {
    UpdateDownloadProgressCallback? onProgress,
  }) async {
    if (asset.sizeBytes <= 0 || asset.sizeBytes > maxApkSizeBytes) {
      throw const AppUpdateSecurityException(
        'El tamaño declarado del APK supera el límite de seguridad de 250 MB.',
      );
    }
    if (!_isAllowedRequestUri(asset.downloadUrl)) {
      throw AppUpdateSecurityException(
        'Origen de descarga no permitido por lista blanca HTTPS: ${asset.downloadUrl}',
      );
    }

    final updatesDir = await _prepareCleanUpdatesDirectory();
    final canonicalDir = Directory(await updatesDir.resolveSymbolicLinks());
    final updatesPrefix = canonicalDir.path.endsWith(Platform.pathSeparator)
        ? canonicalDir.path
        : '${canonicalDir.path}${Platform.pathSeparator}';

    final safeName = sanitizeApkFileName(asset.name);
    final finalPath = '$updatesPrefix$safeName';
    final partPath = '$updatesPrefix$safeName.part';

    if (!finalPath.startsWith(updatesPrefix) ||
        !partPath.startsWith(updatesPrefix) ||
        safeName.contains('..')) {
      throw const AppUpdateSecurityException(
        'Ruta de destino inválida fuera del directorio temporal de actualizaciones.',
      );
    }

    final partFile = File(partPath);
    final finalFile = File(finalPath);
    if (await partFile.exists()) {
      await partFile.delete();
    }

    final client = _httpClientFactory();
    IOSink? sink;
    try {
      final response = await _getWithValidatedRedirects(
        client,
        asset.downloadUrl,
      );

      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw AppUpdateException(
          'Error al descargar APK (HTTP ${response.statusCode}).',
        );
      }

      final reportedTotal =
          response.contentLength > 0 ? response.contentLength : asset.sizeBytes;
      if (reportedTotal > maxApkSizeBytes) {
        await response.drain<void>();
        throw const AppUpdateSecurityException(
          'La respuesta excede el límite máximo permitido de 250 MB.',
        );
      }

      sink = partFile.openWrite();
      var receivedBytes = 0;

      await for (final chunk in response) {
        receivedBytes += chunk.length;
        if (receivedBytes > maxApkSizeBytes ||
            receivedBytes > asset.sizeBytes) {
          throw const AppUpdateException(
            'La descarga excedió el tamaño esperado del asset.',
          );
        }
        sink.add(chunk);
        onProgress?.call(receivedBytes, asset.sizeBytes);
      }

      await sink.flush();
      await sink.close();
      sink = null;

      final actualLength = await partFile.length();
      if (actualLength != asset.sizeBytes) {
        throw AppUpdateException(
          'Tamaño descargado inconsistente ($actualLength B != ${asset.sizeBytes} B).',
        );
      }

      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      return await partFile.rename(finalPath);
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
      } catch (_) {}
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  /// Verifica el permiso de Android y abre el instalador nativo del APK sin borrar el archivo si falta permiso.
  Future<ApkInstallResult> installDownloadedApk(String apkPath) async {
    final apkFile = File(apkPath);
    if (!await apkFile.exists() || !apkPath.toLowerCase().endsWith('.apk')) {
      return const ApkInstallResult(
        status: ApkInstallStatus.failed,
        message: 'El archivo APK descargado no existe en caché temporal.',
      );
    }

    final updatesDir = await _ensureUpdatesDirectory();
    final canonicalDirPath = await updatesDir.resolveSymbolicLinks();
    final canonicalFilePath = await apkFile.resolveSymbolicLinks();
    final dirPrefix = canonicalDirPath.endsWith(Platform.pathSeparator)
        ? canonicalDirPath
        : '$canonicalDirPath${Platform.pathSeparator}';
    if (!canonicalFilePath.startsWith(dirPrefix)) {
      return const ApkInstallResult(
        status: ApkInstallStatus.failed,
        message: 'Ruta de APK fuera del directorio permitido.',
      );
    }

    final canInstall = await canRequestPackageInstalls();
    if (!canInstall) {
      return const ApkInstallResult(
        status: ApkInstallStatus.needsUnknownSourcesPermission,
        message:
            'Habilita "Instalar apps desconocidas" para RS Digital Cockpit.',
      );
    }

    final result = await _openApkFile(apkFile.path);
    if (result.type == ResultType.done) {
      return const ApkInstallResult(status: ApkInstallStatus.launched);
    }
    return ApkInstallResult(
      status: ApkInstallStatus.failed,
      message: result.message.isNotEmpty
          ? result.message
          : 'No se pudo abrir el instalador de paquetes Android.',
    );
  }

  Future<Directory> _ensureUpdatesDirectory() async {
    final tempDir = await _tempDirectoryProvider();
    final dir = Directory(
      '${tempDir.path}${Platform.pathSeparator}$updatesSubdirName',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _prepareCleanUpdatesDirectory() async {
    final dir = await _ensureUpdatesDirectory();
    await for (final entity in dir.list(followLinks: false)) {
      try {
        if (entity is File) {
          await entity.delete();
        }
      } catch (_) {}
    }
    return dir;
  }

  Future<HttpClientResponse> _getWithValidatedRedirects(
    HttpClient client,
    Uri initialUri, {
    Map<String, String>? headers,
  }) async {
    var currentUri = initialUri;

    for (var hop = 0; hop <= maxRedirects; hop++) {
      if (!_isAllowedRequestUri(currentUri)) {
        throw AppUpdateSecurityException(
          'URL bloqueada por lista blanca HTTPS: $currentUri',
        );
      }

      final request = await client.getUrl(currentUri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, userAgent);
      if (headers != null && hop == 0) {
        headers.forEach(request.headers.set);
      }

      final response = await request.close();
      final isRedirect = response.statusCode == HttpStatus.movedPermanently ||
          response.statusCode == HttpStatus.found ||
          response.statusCode == HttpStatus.seeOther ||
          response.statusCode == HttpStatus.temporaryRedirect ||
          response.statusCode == HttpStatus.permanentRedirect;

      if (!isRedirect) {
        return response;
      }

      final location = response.headers.value(HttpHeaders.locationHeader);
      await response.drain<void>();

      if (location == null || location.trim().isEmpty) {
        throw const AppUpdateException(
          'Redirección HTTP sin cabecera Location.',
        );
      }
      if (hop == maxRedirects) {
        throw const AppUpdateSecurityException(
          'Se excedió el límite máximo de 5 redirecciones.',
        );
      }

      final nextUri = currentUri.resolve(location.trim());
      if (!_isAllowedRequestUri(nextUri)) {
        throw AppUpdateSecurityException(
          'Redirección bloqueada fuera de lista blanca HTTPS: $nextUri',
        );
      }
      currentUri = nextUri;
    }

    throw const AppUpdateSecurityException(
      'Se excedió el límite máximo de redirecciones.',
    );
  }
}
