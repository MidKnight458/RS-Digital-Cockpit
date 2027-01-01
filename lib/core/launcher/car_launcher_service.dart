import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/settings/providers/app_settings_provider.dart';

/// Aplicación o actividad lanzable en Android para el Car Launcher y accesos rápidos.
class InstalledCabinApp {
  final String packageName;
  final String? activityName;
  final String label;
  final Uint8List? iconBytes;
  final String? fallbackWebUrl;
  final IconData? fallbackIcon;
  final Color? fallbackColor;

  const InstalledCabinApp({
    required this.packageName,
    this.activityName,
    required this.label,
    this.iconBytes,
    this.fallbackWebUrl,
    this.fallbackIcon,
    this.fallbackColor,
  });

  /// Clave única compatible con pantallas chinas multi-actividad (`pkg/activity`).
  String get appKey {
    final act = activityName?.trim();
    if (act != null && act.isNotEmpty) {
      return '$packageName/$act';
    }
    return packageName;
  }

  /// Permite empatar entradas guardadas tanto con `pkg/activity` como `pkg` heredado.
  bool matchesStoredKey(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return false;
    return trimmed == appKey ||
        (!trimmed.contains('/') && trimmed == packageName);
  }

  static const List<String> _audioKeywords = <String>[
    'dsp',
    'eq',
    'equalizer',
    'ecualizador',
    'sound',
    'sonido',
    'audio',
    'music',
    'musica',
    'música',
    'spotify',
    'radio',
    'viper',
    'wavelet',
    'dolby',
    'amp',
    'mixer',
    'podcast',
    'youtube.music',
  ];

  static const List<String> _navKeywords = <String>[
    'maps',
    'waze',
    'nav',
    'gps',
    'sygic',
    'osmand',
    'tomtom',
    'here',
    'igo',
  ];

  bool get isAudioOrDspApp {
    final haystack = '$label $packageName ${activityName ?? ''}'.toLowerCase();
    for (final kw in _audioKeywords) {
      if (haystack.contains(kw)) return true;
    }
    return false;
  }

  bool get isNavigationApp {
    final haystack = '$label $packageName ${activityName ?? ''}'.toLowerCase();
    for (final kw in _navKeywords) {
      if (haystack.contains(kw)) return true;
    }
    return false;
  }
}

class CarLauncherService {
  static const MethodChannel _launcherChannel =
      MethodChannel('com.renaultsport.clio172/launcher');

  Future<bool> launchPackage(
    String packageName, {
    String? activityName,
    String? fallbackWebUrl,
    bool splitScreen = false,
  }) async {
    try {
      HapticFeedback.lightImpact();
      final act = activityName?.trim();
      final ok = await _launcherChannel.invokeMethod<bool>(
        'launchExternalApp',
        <String, dynamic>{
          'packageName': packageName,
          if (act != null && act.isNotEmpty) 'activityName': act,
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
        final pkg = (map['packageName'] as String? ?? '').trim();
        if (pkg.isEmpty) continue;
        final rawAct = (map['activityName'] as String?)?.trim();
        final act = (rawAct != null && rawAct.isNotEmpty) ? rawAct : null;
        final rawLabel = (map['label'] as String?)?.trim();
        final label =
            (rawLabel != null && rawLabel.isNotEmpty) ? rawLabel : pkg;
        final rawIcon = map['iconBytes'];
        final Uint8List? iconBytes = rawIcon is Uint8List
            ? rawIcon
            : (rawIcon is List<int> ? Uint8List.fromList(rawIcon) : null);
        apps.add(
          InstalledCabinApp(
            packageName: pkg,
            activityName: act,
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
  final List<String> recentAppKeys;
  final List<InstalledCabinApp> installedApps;
  final bool isLoadingApps;
  final bool hasFullInstalledAppsCatalog;

  const CabinLauncherState({
    this.favoritePackages = const <String>[],
    this.recentAppKeys = const <String>[],
    this.installedApps = const <InstalledCabinApp>[],
    this.isLoadingApps = false,
    this.hasFullInstalledAppsCatalog = false,
  });

  InstalledCabinApp? findInstalledByKey(String? key) {
    final trimmed = key?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    for (final app in installedApps) {
      if (app.appKey == trimmed) return app;
    }
    final pkgOnly = trimmed.split('/').first;
    for (final app in installedApps) {
      if (app.packageName == pkgOnly) return app;
    }
    return null;
  }

  InstalledCabinApp _resolveStoredKey(String key) {
    final exact = findInstalledByKey(key);
    if (exact != null) return exact;
    final slashIdx = key.indexOf('/');
    final pkg = slashIdx >= 0 ? key.substring(0, slashIdx) : key;
    final act = slashIdx >= 0 ? key.substring(slashIdx + 1) : null;
    return InstalledCabinApp(
      packageName: pkg,
      activityName: (act != null && act.isNotEmpty) ? act : null,
      label: pkg.split('.').last,
      fallbackIcon: Icons.apps_rounded,
    );
  }

  List<InstalledCabinApp> get favoriteApps =>
      favoritePackages.map(_resolveStoredKey).toList(growable: false);

  List<InstalledCabinApp> get recentApps =>
      recentAppKeys.map(_resolveStoredKey).toList(growable: false);

  bool isFavorite(InstalledCabinApp app) =>
      favoritePackages.any(app.matchesStoredKey);

  int favoriteIndex(InstalledCabinApp app) =>
      favoritePackages.indexWhere(app.matchesStoredKey);

  CabinLauncherState copyWith({
    List<String>? favoritePackages,
    List<String>? recentAppKeys,
    List<InstalledCabinApp>? installedApps,
    bool? isLoadingApps,
    bool? hasFullInstalledAppsCatalog,
  }) {
    return CabinLauncherState(
      favoritePackages: favoritePackages ?? this.favoritePackages,
      recentAppKeys: recentAppKeys ?? this.recentAppKeys,
      installedApps: installedApps ?? this.installedApps,
      isLoadingApps: isLoadingApps ?? this.isLoadingApps,
      hasFullInstalledAppsCatalog:
          hasFullInstalledAppsCatalog ?? this.hasFullInstalledAppsCatalog,
    );
  }
}

class CabinLauncherNotifier extends Notifier<CabinLauncherState> {
  static const int maxFavorites = 24;
  static const int maxRecentApps = 6;
  static const String _prefFavoritesKey = 'rs_cabin_favorite_apps_v2';
  static const String _prefRecentKey = 'rs_cabin_recent_apps_v1';
  int _activeCatalogConsumers = 0;

  @override
  CabinLauncherState build() {
    _loadSavedFavorites();
    return const CabinLauncherState();
  }

  /// Marca que un selector/cajón de apps está abierto para no podar el catálogo mientras tanto.
  void beginCatalogSession() {
    _activeCatalogConsumers++;
  }

  /// Libera la sesión de selector/cajón y poda iconos no esenciales cuando no queden consumidores.
  void endCatalogSession({
    Iterable<String> extraKeepKeys = const <String>[],
  }) {
    if (_activeCatalogConsumers > 0) {
      _activeCatalogConsumers--;
    }
    if (_activeCatalogConsumers == 0) {
      pruneNonEssentialInstalledApps(extraKeepKeys: extraKeepKeys);
    }
  }

  Future<void> _loadSavedFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedFavs = prefs.getStringList(_prefFavoritesKey);
      final savedRecent = prefs.getStringList(_prefRecentKey);
      if (savedFavs != null || savedRecent != null) {
        state = state.copyWith(
          favoritePackages: savedFavs ?? state.favoritePackages,
          recentAppKeys: savedRecent ?? state.recentAppKeys,
        );
        if ((savedFavs != null && savedFavs.isNotEmpty) ||
            (savedRecent != null && savedRecent.isNotEmpty)) {
          await loadInstalledApps();
          pruneNonEssentialInstalledApps();
        }
      }
    } catch (_) {}
  }

  Future<void> loadInstalledApps({bool forceRefresh = false}) async {
    if (state.isLoadingApps) return;
    if (state.hasFullInstalledAppsCatalog &&
        state.installedApps.isNotEmpty &&
        !forceRefresh) {
      return;
    }

    state = state.copyWith(isLoadingApps: true);
    final apps =
        await ref.read(carLauncherServiceProvider).getInstalledLaunchableApps();
    state = state.copyWith(
      installedApps: apps,
      isLoadingApps: false,
      hasFullInstalledAppsCatalog: true,
    );
  }

  /// Libera iconos PNG en RAM de apps que no están en favoritos, recientes ni DSP.
  void pruneNonEssentialInstalledApps({
    Iterable<String> extraKeepKeys = const <String>[],
    bool force = false,
  }) {
    if (_activeCatalogConsumers > 0 && !force) return;
    if (state.installedApps.isEmpty) {
      if (state.hasFullInstalledAppsCatalog) {
        state = state.copyWith(hasFullInstalledAppsCatalog: false);
      }
      return;
    }
    final keepKeys = <String>{
      ...state.favoritePackages,
      ...state.recentAppKeys,
      ...extraKeepKeys,
    };
    try {
      final dspKey = ref.read(appSettingsProvider).multimediaDspShortcut.appKey;
      if (dspKey.isNotEmpty) {
        keepKeys.add(dspKey);
      }
    } catch (_) {}

    final kept = keepKeys.isEmpty
        ? const <InstalledCabinApp>[]
        : state.installedApps
            .where((app) => keepKeys.any(app.matchesStoredKey))
            .toList(growable: false);
    state = state.copyWith(
      installedApps: kept,
      hasFullInstalledAppsCatalog: false,
    );
  }

  Future<void> _persistFavorites(List<String> next) async {
    state = state.copyWith(favoritePackages: List<String>.unmodifiable(next));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefFavoritesKey, next);
    } catch (_) {}
  }

  Future<void> _persistRecent(List<String> next) async {
    state = state.copyWith(recentAppKeys: List<String>.unmodifiable(next));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefRecentKey, next);
    } catch (_) {}
  }

  int _findMatchingIndex(List<String> list, String appKey) {
    final pkgOnly = appKey.split('/').first;
    final exactIdx = list.indexOf(appKey);
    if (exactIdx >= 0) return exactIdx;
    return list.indexWhere((entry) => !entry.contains('/') && entry == pkgOnly);
  }

  Future<void> toggleFavorite(String appKey) async {
    final trimmed = appKey.trim();
    if (trimmed.isEmpty) return;
    final current = List<String>.from(state.favoritePackages);
    final idx = _findMatchingIndex(current, trimmed);
    if (idx >= 0) {
      current.removeAt(idx);
    } else {
      if (current.length >= maxFavorites) return;
      current.add(trimmed);
    }
    await _persistFavorites(current);
  }

  Future<void> moveFavorite(int fromIndex, int toIndex) async {
    final current = List<String>.from(state.favoritePackages);
    if (fromIndex < 0 ||
        fromIndex >= current.length ||
        toIndex < 0 ||
        toIndex >= current.length ||
        fromIndex == toIndex) {
      return;
    }
    final moved = current.removeAt(fromIndex);
    current.insert(toIndex, moved);
    await _persistFavorites(current);
  }

  Future<void> moveFavoriteToFront(String appKey) async {
    final trimmed = appKey.trim();
    if (trimmed.isEmpty) return;
    final current = List<String>.from(state.favoritePackages);
    final idx = _findMatchingIndex(current, trimmed);
    if (idx >= 0) {
      final existing = current.removeAt(idx);
      current.insert(0, existing);
    } else {
      if (current.length >= maxFavorites) {
        current.removeLast();
      }
      current.insert(0, trimmed);
    }
    await _persistFavorites(current);
  }

  Future<void> recordRecentLaunch(String appKey) async {
    final trimmed = appKey.trim();
    if (trimmed.isEmpty) return;
    final current = List<String>.from(state.recentAppKeys);
    final idx = _findMatchingIndex(current, trimmed);
    if (idx >= 0) {
      current.removeAt(idx);
    }
    current.insert(0, trimmed);
    if (current.length > maxRecentApps) {
      current.removeRange(maxRecentApps, current.length);
    }
    await _persistRecent(current);
  }

  Future<bool> launchApp(
    InstalledCabinApp app, {
    bool splitScreen = false,
  }) async {
    await recordRecentLaunch(app.appKey);
    return ref.read(carLauncherServiceProvider).launchPackage(
          app.packageName,
          activityName: app.activityName,
          fallbackWebUrl: app.fallbackWebUrl,
          splitScreen: splitScreen,
        );
  }
}

final cabinLauncherProvider =
    NotifierProvider<CabinLauncherNotifier, CabinLauncherState>(
  CabinLauncherNotifier.new,
);
