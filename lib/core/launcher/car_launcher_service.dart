import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Aplicación instalada en Android para el cajón del Car Launcher y accesos favoritos.
class InstalledCabinApp {
  final String packageName;
  final String label;
  final Uint8List? iconBytes;
  final String? fallbackWebUrl;
  final IconData? fallbackIcon;
  final Color? fallbackColor;

  const InstalledCabinApp({
    required this.packageName,
    required this.label,
    this.iconBytes,
    this.fallbackWebUrl,
    this.fallbackIcon,
    this.fallbackColor,
  });
}

class CarLauncherService {
  static const MethodChannel _launcherChannel =
      MethodChannel('com.renaultsport.clio172/launcher');

  Future<bool> launchPackage(
    String packageName, {
    String? fallbackWebUrl,
    bool splitScreen = false,
  }) async {
    try {
      HapticFeedback.lightImpact();
      final ok = await _launcherChannel.invokeMethod<bool>(
        'launchExternalApp',
        <String, dynamic>{
          'packageName': packageName,
          if (fallbackWebUrl != null) 'fallbackUrl': fallbackWebUrl,
          'splitScreen': splitScreen,
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<List<InstalledCabinApp>> getInstalledLaunchableApps() async {
    try {
      final raw = await _launcherChannel
          .invokeMethod<List<dynamic>>('getInstalledLaunchableApps');
      if (raw == null) return const <InstalledCabinApp>[];
      final apps = <InstalledCabinApp>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final pkg = map['packageName'] as String? ?? '';
        final label = map['label'] as String? ?? pkg;
        if (pkg.isEmpty) continue;
        final rawIcon = map['iconBytes'];
        final Uint8List? iconBytes = rawIcon is Uint8List
            ? rawIcon
            : (rawIcon is List<int> ? Uint8List.fromList(rawIcon) : null);
        apps.add(
          InstalledCabinApp(
            packageName: pkg,
            label: label,
            iconBytes: iconBytes,
          ),
        );
      }
      return apps;
    } catch (_) {
      return const <InstalledCabinApp>[];
    }
  }

  Future<bool> openAndroid17DefaultLauncherSelector() async {
    try {
      final ok =
          await _launcherChannel.invokeMethod<bool>('openHomeLauncherSettings');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}

final carLauncherServiceProvider = Provider<CarLauncherService>((ref) {
  return CarLauncherService();
});

class CabinLauncherState {
  final List<String> favoritePackages;
  final List<InstalledCabinApp> installedApps;
  final bool isLoadingApps;

  const CabinLauncherState({
    this.favoritePackages = const <String>[],
    this.installedApps = const <InstalledCabinApp>[],
    this.isLoadingApps = false,
  });

  List<InstalledCabinApp> get favoriteApps {
    final installedByPkg = <String, InstalledCabinApp>{
      for (final app in installedApps) app.packageName: app,
    };

    final result = <InstalledCabinApp>[];
    for (final pkg in favoritePackages) {
      final installed = installedByPkg[pkg];
      if (installed != null) {
        result.add(installed);
      } else {
        result.add(
          InstalledCabinApp(
            packageName: pkg,
            label: pkg.split('.').last,
            fallbackIcon: Icons.apps_rounded,
          ),
        );
      }
    }
    return result;
  }

  CabinLauncherState copyWith({
    List<String>? favoritePackages,
    List<InstalledCabinApp>? installedApps,
    bool? isLoadingApps,
  }) {
    return CabinLauncherState(
      favoritePackages: favoritePackages ?? this.favoritePackages,
      installedApps: installedApps ?? this.installedApps,
      isLoadingApps: isLoadingApps ?? this.isLoadingApps,
    );
  }
}

class CabinLauncherNotifier extends Notifier<CabinLauncherState> {
  static const String _prefFavoritesKey = 'rs_cabin_favorite_apps_v2';

  @override
  CabinLauncherState build() {
    _loadSavedFavorites();
    return const CabinLauncherState();
  }

  Future<void> _loadSavedFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefFavoritesKey);
      if (saved != null) {
        state = state.copyWith(favoritePackages: saved);
        if (saved.isNotEmpty) {
          await loadInstalledApps();
        }
      }
    } catch (_) {}
  }

  Future<void> loadInstalledApps({bool forceRefresh = false}) async {
    if (state.isLoadingApps) return;
    if (state.installedApps.isNotEmpty && !forceRefresh) return;

    state = state.copyWith(isLoadingApps: true);
    final apps =
        await ref.read(carLauncherServiceProvider).getInstalledLaunchableApps();
    state = state.copyWith(
      installedApps: apps,
      isLoadingApps: false,
    );
  }

  Future<void> toggleFavorite(String packageName) async {
    final current = List<String>.from(state.favoritePackages);
    if (current.contains(packageName)) {
      current.remove(packageName);
    } else {
      if (current.length >= 12) return;
      current.add(packageName);
    }
    state = state.copyWith(favoritePackages: current);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefFavoritesKey, current);
    } catch (_) {}
  }
}

final cabinLauncherProvider =
    NotifierProvider<CabinLauncherNotifier, CabinLauncherState>(
  CabinLauncherNotifier.new,
);
