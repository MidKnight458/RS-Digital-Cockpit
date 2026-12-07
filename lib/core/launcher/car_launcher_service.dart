import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Aplicación externa del Dock de Cabina en RS Digital Cockpit
class CabinExternalApp {
  final String name;
  final String packageName;
  final String fallbackWebUrl;
  final IconData icon;
  final Color brandColor;

  const CabinExternalApp({
    required this.name,
    required this.packageName,
    required this.fallbackWebUrl,
    required this.icon,
    required this.brandColor,
  });
}

/// Aplicación instalada en Android (o acceso directo favorito) para el cajón del Car Launcher.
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

  static const List<CabinExternalApp> kQuickCabinApps = <CabinExternalApp>[
    CabinExternalApp(
      name: 'Spotify',
      packageName: 'com.spotify.music',
      fallbackWebUrl: 'https://open.spotify.com',
      icon: Icons.music_note_rounded,
      brandColor: Color(0xFF1DB954),
    ),
    CabinExternalApp(
      name: 'Waze',
      packageName: 'com.waze',
      fallbackWebUrl: 'https://www.waze.com/live-map',
      icon: Icons.navigation_rounded,
      brandColor: Color(0xFF33CCFF),
    ),
    CabinExternalApp(
      name: 'Google Maps',
      packageName: 'com.google.android.apps.maps',
      fallbackWebUrl: 'https://maps.google.com',
      icon: Icons.location_on_rounded,
      brandColor: Color(0xFF34A853),
    ),
    CabinExternalApp(
      name: 'YouTube Music',
      packageName: 'com.google.android.apps.youtube.music',
      fallbackWebUrl: 'https://music.youtube.com',
      icon: Icons.play_circle_fill_rounded,
      brandColor: Color(0xFFFF0033),
    ),
  ];

  Future<bool> launchCabinApp(
    CabinExternalApp app, {
    bool splitScreen = false,
  }) {
    return launchPackage(
      app.packageName,
      fallbackWebUrl: app.fallbackWebUrl,
      splitScreen: splitScreen,
    );
  }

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
    this.favoritePackages = const <String>[
      'com.spotify.music',
      'com.waze',
      'com.google.android.apps.maps',
      'com.google.android.apps.youtube.music',
    ],
    this.installedApps = const <InstalledCabinApp>[],
    this.isLoadingApps = false,
  });

  List<InstalledCabinApp> get favoriteApps {
    final installedByPkg = <String, InstalledCabinApp>{
      for (final app in installedApps) app.packageName: app,
    };
    final quickByPkg = <String, CabinExternalApp>{
      for (final app in CarLauncherService.kQuickCabinApps)
        app.packageName: app,
    };

    final result = <InstalledCabinApp>[];
    for (final pkg in favoritePackages) {
      final installed = installedByPkg[pkg];
      final quick = quickByPkg[pkg];
      if (installed != null) {
        result.add(
          InstalledCabinApp(
            packageName: installed.packageName,
            label: installed.label,
            iconBytes: installed.iconBytes,
            fallbackWebUrl: quick?.fallbackWebUrl,
            fallbackIcon: quick?.icon,
            fallbackColor: quick?.brandColor,
          ),
        );
      } else if (quick != null) {
        result.add(
          InstalledCabinApp(
            packageName: quick.packageName,
            label: quick.name,
            fallbackWebUrl: quick.fallbackWebUrl,
            fallbackIcon: quick.icon,
            fallbackColor: quick.brandColor,
          ),
        );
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
  static const String _prefFavoritesKey = 'rs_cabin_favorite_apps_v1';

  @override
  CabinLauncherState build() {
    _loadSavedFavorites();
    return const CabinLauncherState();
  }

  Future<void> _loadSavedFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefFavoritesKey);
      if (saved != null && saved.isNotEmpty) {
        state = state.copyWith(favoritePackages: saved);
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
