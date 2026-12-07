/// Parser y comparador semántico para versiones de aplicación y tags GitHub (`v1.2.3`, `1.2.3+10`).
class AppVersion implements Comparable<AppVersion> {
  final int major;
  final int minor;
  final int patch;
  final int? buildNumber;

  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.buildNumber,
  });

  static final RegExp _pattern = RegExp(
    r'^[vV]?(\d+)\.(\d+)(?:\.(\d+))?(?:\+(\d+))?$',
  );

  /// Parsea etiquetas como `v1.2.3`, `1.2.3+10` o `1.2`. Retorna `null` si no cumple formato semántico estable.
  static AppVersion? tryParse(String raw) {
    final trimmed = raw.trim();
    final match = _pattern.firstMatch(trimmed);
    if (match == null) return null;

    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2)!);
    final patch = match.group(3) != null ? int.tryParse(match.group(3)!) : 0;
    final buildNumber =
        match.group(4) != null ? int.tryParse(match.group(4)!) : null;
    if (major == null || minor == null || patch == null) return null;

    return AppVersion(
      major: major,
      minor: minor,
      patch: patch,
      buildNumber: buildNumber,
    );
  }

  factory AppVersion.parse(String raw) {
    final parsed = tryParse(raw);
    if (parsed == null) {
      throw FormatException('Versión semántica inválida: "$raw"');
    }
    return parsed;
  }

  String get displayTag => 'v$major.$minor.$patch';

  @override
  int compareTo(AppVersion other) {
    final majDiff = major.compareTo(other.major);
    if (majDiff != 0) return majDiff;

    final minDiff = minor.compareTo(other.minor);
    if (minDiff != 0) return minDiff;

    final patchDiff = patch.compareTo(other.patch);
    if (patchDiff != 0) return patchDiff;

    if (buildNumber != null && other.buildNumber != null) {
      return buildNumber!.compareTo(other.buildNumber!);
    }
    return 0;
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;
  bool operator >=(AppVersion other) => compareTo(other) >= 0;
  bool operator <(AppVersion other) => compareTo(other) < 0;
  bool operator <=(AppVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppVersion &&
        other.major == major &&
        other.minor == minor &&
        other.patch == patch &&
        other.buildNumber == buildNumber;
  }

  @override
  int get hashCode => Object.hash(major, minor, patch, buildNumber);

  @override
  String toString() => buildNumber != null
      ? '$major.$minor.$patch+$buildNumber'
      : '$major.$minor.$patch';
}

/// Asset `.apk` dentro de una release de GitHub.
class GitHubReleaseAsset {
  final String name;
  final Uri downloadUrl;
  final int sizeBytes;

  const GitHubReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
  });

  double get sizeMb => sizeBytes / (1024 * 1024);
}

/// Información validada de la última release estable publicada en GitHub.
class GitHubReleaseInfo {
  final String tagName;
  final AppVersion version;
  final String title;
  final String releaseNotes;
  final Uri htmlUrl;
  final DateTime? publishedAt;
  final GitHubReleaseAsset apkAsset;

  const GitHubReleaseInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.releaseNotes,
    required this.htmlUrl,
    this.publishedAt,
    required this.apkAsset,
  });
}

/// Resultado de consultar `/releases/latest` frente a la versión instalada.
class UpdateCheckResult {
  final String installedVersion;
  final GitHubReleaseInfo? latestRelease;

  const UpdateCheckResult({
    required this.installedVersion,
    this.latestRelease,
  });

  bool get hasUpdate => latestRelease != null;
}

/// Estado del intento de lanzar el instalador nativo Android para un APK descargado.
enum ApkInstallStatus {
  launched,
  needsUnknownSourcesPermission,
  failed,
}

class ApkInstallResult {
  final ApkInstallStatus status;
  final String? message;

  const ApkInstallResult({
    required this.status,
    this.message,
  });
}

class AppUpdateException implements Exception {
  final String message;

  const AppUpdateException(this.message);

  @override
  String toString() => message;
}

class AppUpdateSecurityException extends AppUpdateException {
  const AppUpdateSecurityException(super.message);
}
