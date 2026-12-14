import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_l10n.dart';
import '../../features/auth_profile/providers/auth_profile_providers.dart';
import 'app_theme.dart';

/// Notifier para gestionar el Tema Dinámico (Night Stage, Daylight Cup o Auto del Sistema Android)
/// Cumplimiento estricto: Gestión 100% reactiva mediante Notifier de Riverpod.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const String _legacyPrefKey = 'clio_rs_theme_mode';
  static const String _prefModeKey = 'clio_rs_theme_mode_v2';

  @override
  ThemeMode build() {
    _loadSavedTheme();
    return ThemeMode.system;
  }

  Future<void> _loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedMode = prefs.getString(_prefModeKey);
      if (savedMode != null) {
        switch (savedMode) {
          case 'system':
            state = ThemeMode.system;
            return;
          case 'light':
            state = ThemeMode.light;
            return;
          case 'dark':
            state = ThemeMode.dark;
            return;
        }
      }

      if (prefs.containsKey(_legacyPrefKey)) {
        final isLight = prefs.getBool(_legacyPrefKey) ?? false;
        final migrated = isLight ? ThemeMode.light : ThemeMode.dark;
        state = migrated;
        await prefs.setString(_prefModeKey, migrated.name);
      }
    } catch (_) {
      // Fallback defensivo en caso de error de lectura local
    }
  }

  Future<void> toggleTheme() async {
    final nextMode = switch (state) {
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.light => ThemeMode.system,
      ThemeMode.system => ThemeMode.dark,
    };
    await setThemeMode(nextMode);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefModeKey, mode.name);
      if (mode != ThemeMode.system) {
        await prefs.setBool(_legacyPrefKey, mode == ThemeMode.light);
      }
    } catch (_) {}
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Notifier para el Skin de los Relojes (Sagem 2004, Ragnotti Cup, Clio V6)
class ClusterSkinNotifier extends Notifier<ClusterSkinEdition> {
  static const String _skinPrefKey = 'rs_active_cluster_skin';

  @override
  ClusterSkinEdition build() {
    _loadSavedSkin();
    return ClusterSkinEdition.sagem2004Phase2;
  }

  Future<void> _loadSavedSkin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedName = prefs.getString(_skinPrefKey);
      if (savedName != null) {
        final match =
            ClusterSkinEdition.values.where((s) => s.name == savedName);
        if (match.isNotEmpty) {
          state = match.first;
        }
      }
    } catch (_) {}
  }

  Future<void> selectSkin(ClusterSkinEdition skin) async {
    state = skin;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_skinPrefKey, skin.name);
    } catch (_) {}
  }
}

final clusterSkinProvider =
    NotifierProvider<ClusterSkinNotifier, ClusterSkinEdition>(
  ClusterSkinNotifier.new,
);

/// Notifier para el Estilo Global de Interfaz (Moderno, R.S. Monitor, Renault LCD).
class CockpitUiStyleNotifier extends Notifier<CockpitUiStyle> {
  static const String _prefStyleKey = 'rs_cockpit_ui_style_v1';

  @override
  CockpitUiStyle build() {
    _loadSavedStyle();
    return CockpitUiStyle.modern;
  }

  Future<void> _loadSavedStyle() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefStyleKey);
      if (raw != null) {
        state = CockpitUiStyle.fromName(raw);
      }
    } catch (_) {}
  }

  Future<void> setStyle(CockpitUiStyle style) async {
    state = style;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefStyleKey, style.name);
    } catch (_) {}
  }

  Future<void> cycleStyle() async {
    const values = CockpitUiStyle.values;
    final next = values[(values.indexOf(state) + 1) % values.length];
    await setStyle(next);
  }
}

final cockpitUiStyleProvider =
    NotifierProvider<CockpitUiStyleNotifier, CockpitUiStyle>(
  CockpitUiStyleNotifier.new,
);

/// Notifier persistente de colores RGB personalizados para **R.S. Monitor** (Oscuro y Claro).
class RsMonitorColorsNotifier extends Notifier<RsMonitorCustomColors> {
  static const String _prefColorsKey = 'rs_monitor_custom_colors_v1';

  @override
  RsMonitorCustomColors build() {
    _loadSaved();
    return RsMonitorCustomColors.defaults;
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefColorsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        state = RsMonitorCustomColors.fromJson(decoded);
      } else if (decoded is Map) {
        state = RsMonitorCustomColors.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
  }

  Future<void> _persist(RsMonitorCustomColors next) async {
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefColorsKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  Future<void> setDarkBg(Color c) => _persist(state.copyWith(darkBg: c));
  Future<void> setDarkInk(Color c) => _persist(state.copyWith(darkInk: c));
  Future<void> setLightBg(Color c) => _persist(state.copyWith(lightBg: c));
  Future<void> setLightInk(Color c) => _persist(state.copyWith(lightInk: c));
  Future<void> applyColors(RsMonitorCustomColors next) => _persist(next);

  Future<void> applyInvertedFromDark() => _persist(
        state.copyWith(lightBg: state.darkInk, lightInk: state.darkBg),
      );

  Future<void> resetDefaults() => _persist(RsMonitorCustomColors.defaults);
}

final rsMonitorColorsProvider =
    NotifierProvider<RsMonitorColorsNotifier, RsMonitorCustomColors>(
  RsMonitorColorsNotifier.new,
);

/// Preset personalizado de colores **R.S. Monitor** con marca de tiempo para sincronización entre dispositivos.
@immutable
class RsMonitorSyncedPreset {
  final RsMonitorCustomColors colors;
  final int updatedAtMs;
  final bool syncedToCloud;

  const RsMonitorSyncedPreset({
    required this.colors,
    required this.updatedAtMs,
    this.syncedToCloud = false,
  });

  RsMonitorSyncedPreset copyWith({
    RsMonitorCustomColors? colors,
    int? updatedAtMs,
    bool? syncedToCloud,
  }) {
    return RsMonitorSyncedPreset(
      colors: colors ?? this.colors,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      syncedToCloud: syncedToCloud ?? this.syncedToCloud,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'colors': colors.toJson(),
        'updatedAtMs': updatedAtMs,
        'syncedToCloud': syncedToCloud,
      };

  factory RsMonitorSyncedPreset.fromJson(
    Map<String, dynamic> json, {
    bool? syncedOverride,
  }) {
    final rawColors = json['colors'];
    final colorsMap = rawColors is Map<String, dynamic>
        ? rawColors
        : (rawColors is Map
            ? Map<String, dynamic>.from(rawColors)
            : <String, dynamic>{});
    return RsMonitorSyncedPreset(
      colors: RsMonitorCustomColors.fromJson(colorsMap),
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      syncedToCloud:
          syncedOverride ?? (json['syncedToCloud'] as bool? ?? false),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RsMonitorSyncedPreset &&
        other.colors == colors &&
        other.updatedAtMs == updatedAtMs &&
        other.syncedToCloud == syncedToCloud;
  }

  @override
  int get hashCode => Object.hash(colors, updatedAtMs, syncedToCloud);
}

/// Estado reactivo de sincronización para **Mi Preset** en Firebase Realtime Database.
@immutable
class RsMonitorSyncedPresetState {
  final RsMonitorSyncedPreset? preset;
  final bool isSyncing;
  final String? statusMessage;
  final bool isSignedIn;

  const RsMonitorSyncedPresetState({
    this.preset,
    this.isSyncing = false,
    this.statusMessage,
    this.isSignedIn = false,
  });

  RsMonitorSyncedPresetState copyWith({
    RsMonitorSyncedPreset? preset,
    bool clearPreset = false,
    bool? isSyncing,
    String? statusMessage,
    bool clearStatus = false,
    bool? isSignedIn,
  }) {
    return RsMonitorSyncedPresetState(
      preset: clearPreset ? null : (preset ?? this.preset),
      isSyncing: isSyncing ?? this.isSyncing,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      isSignedIn: isSignedIn ?? this.isSignedIn,
    );
  }
}

class _PresetRtdbResponse {
  final int statusCode;
  final dynamic data;
  const _PresetRtdbResponse(this.statusCode, this.data);
}

/// Sincronizador local + Firebase Realtime Database para el preset personalizado RGB de **R.S. Monitor**.
class RsMonitorSyncedPresetNotifier
    extends Notifier<RsMonitorSyncedPresetState> {
  static const String _prefGlobalPresetKey = 'rs_monitor_custom_preset_v1';
  static const List<String> _candidateDbUrls = <String>[
    'https://rs-digital-cockpit-default-rtdb.firebaseio.com',
    'https://rs-digital-cockpit-default-rtdb.us-central1.firebasedatabase.app',
    'https://rs-digital-cockpit-default-rtdb.europe-west1.firebasedatabase.app',
    'https://rs-digital-cockpit-default-rtdb.asia-southeast1.firebasedatabase.app',
  ];

  StreamSubscription<DatabaseEvent>? _rtdbSubscription;
  String? _resolvedDbUrl;
  int _syncGeneration = 0;
  bool _disposed = false;

  String _userPrefKey(String uid) => 'rs_monitor_custom_preset_v1_$uid';

  bool _isActive(int gen) => !_disposed && gen == _syncGeneration;

  /// Resuelve conflictos entre copia local y copia remota usando el timestamp más reciente.
  static RsMonitorSyncedPreset? mergeByTimestamp(
    RsMonitorSyncedPreset? local,
    RsMonitorSyncedPreset? remote,
  ) {
    if (local == null && remote == null) return null;
    if (local == null) return remote!.copyWith(syncedToCloud: true);
    if (remote == null) return local;
    if (remote.updatedAtMs >= local.updatedAtMs) {
      return remote.copyWith(syncedToCloud: true);
    }
    return local;
  }

  String? _resolveUid() {
    final pilotUid = ref.read(pilotAuthProvider)?.uid;
    if (pilotUid != null && pilotUid.isNotEmpty) return pilotUid;
    try {
      if (Firebase.apps.isNotEmpty) {
        return FirebaseAuth.instance.currentUser?.uid;
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _getFirebaseIdToken() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        return await FirebaseAuth.instance.currentUser?.getIdToken();
      }
    } catch (_) {}
    return null;
  }

  FirebaseDatabase? _getDatabaseForUrl(String url) {
    try {
      if (Firebase.apps.isEmpty) return null;
      return FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: url,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  RsMonitorSyncedPresetState build() {
    final watchedUid = ref.watch(pilotAuthProvider.select((p) => p?.uid));
    var uid = watchedUid;
    if (uid == null) {
      try {
        if (Firebase.apps.isNotEmpty) {
          uid = FirebaseAuth.instance.currentUser?.uid;
        }
      } catch (_) {}
    }

    final gen = ++_syncGeneration;
    _disposed = false;

    ref.onDispose(() {
      _disposed = true;
      _rtdbSubscription?.cancel();
      _rtdbSubscription = null;
    });

    _rtdbSubscription?.cancel();
    _rtdbSubscription = null;

    if (uid != null && uid.isNotEmpty) {
      final activeUid = uid;
      Future.microtask(() => _initializeForUser(activeUid, gen));
      return const RsMonitorSyncedPresetState(isSignedIn: true);
    }

    Future.microtask(() => _loadLocalGuest(gen));
    return const RsMonitorSyncedPresetState(isSignedIn: false);
  }

  Future<RsMonitorSyncedPreset?> _loadLocal({String? uid}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String? raw;
      if (uid != null && uid.isNotEmpty) {
        raw = prefs.getString(_userPrefKey(uid));
        if (raw == null || raw.isEmpty) {
          final globalRaw = prefs.getString(_prefGlobalPresetKey);
          if (globalRaw != null && globalRaw.isNotEmpty) {
            raw = globalRaw;
            await prefs.setString(_userPrefKey(uid), globalRaw);
          }
        }
      } else {
        raw = prefs.getString(_prefGlobalPresetKey);
      }
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return RsMonitorSyncedPreset.fromJson(decoded);
      }
      if (decoded is Map) {
        return RsMonitorSyncedPreset.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return null;
  }

  Future<void> _persistLocal(
    RsMonitorSyncedPreset preset, {
    String? uid,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(preset.toJson());
      await prefs.setString(_prefGlobalPresetKey, encoded);
      if (uid != null && uid.isNotEmpty) {
        await prefs.setString(_userPrefKey(uid), encoded);
      }
    } catch (_) {}
  }

  Future<void> _loadLocalGuest(int gen) async {
    final local = await _loadLocal();
    if (!_isActive(gen)) return;
    state = RsMonitorSyncedPresetState(
      preset: local,
      isSyncing: false,
      isSignedIn: false,
      statusMessage: AppL10n.pickSystem(
        'Inicia sesión en Ajustes -> Cuenta para sincronizar Mi Preset entre dispositivos.',
        'Sign in under Settings -> Account to sync My Preset across devices.',
      ),
    );
  }

  Future<void> _initializeForUser(String uid, int gen) async {
    final local = await _loadLocal(uid: uid);
    if (!_isActive(gen)) return;
    if (local != null) {
      state = state.copyWith(preset: local, isSignedIn: true);
    }
    await _syncBidirectionalWithCloud(uid, gen, seedLocal: local);
  }

  Future<_PresetRtdbResponse?> _restRequest(
    String method,
    String baseUrl,
    String path, {
    String? idToken,
    Object? body,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final cleanBase = baseUrl.endsWith('/')
          ? baseUrl.substring(0, baseUrl.length - 1)
          : baseUrl;
      final authQuery = (idToken != null && idToken.isNotEmpty)
          ? '?auth=${Uri.encodeQueryComponent(idToken)}'
          : '';
      final uri = Uri.parse('$cleanBase/$path.json$authQuery');
      final req =
          await client.openUrl(method, uri).timeout(const Duration(seconds: 5));
      req.headers.set('Accept', 'application/json');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final resp = await req.close().timeout(const Duration(seconds: 6));
      final text = await resp
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 6));
      dynamic decoded;
      if (text.trim().isNotEmpty && text.trim() != 'null') {
        try {
          decoded = jsonDecode(text);
        } catch (_) {
          decoded = text;
        }
      }
      return _PresetRtdbResponse(resp.statusCode, decoded);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<(String?, _PresetRtdbResponse?)> _probeActiveDatabase(
    String uid, {
    String? idToken,
  }) async {
    final urls =
        _resolvedDbUrl != null ? <String>[_resolvedDbUrl!] : _candidateDbUrls;

    final responses = await Future.wait(
      urls.map(
        (url) async => (
          url,
          await _restRequest(
            'GET',
            url,
            'user_preferences/$uid/rs_monitor_custom_preset',
            idToken: idToken,
          ),
        ),
      ),
    );

    for (final (url, resp) in responses) {
      if (resp != null && resp.statusCode == 200) {
        _resolvedDbUrl = url;
        return (url, resp);
      }
    }

    for (final (url, resp) in responses) {
      if (resp != null && (resp.statusCode == 401 || resp.statusCode == 403)) {
        _resolvedDbUrl = url;
        return (url, resp);
      }
    }

    return (null, null);
  }

  RsMonitorSyncedPreset? _parseRemotePreset(dynamic raw) {
    if (raw is! Map) return null;
    return RsMonitorSyncedPreset.fromJson(
      Map<String, dynamic>.from(raw),
      syncedOverride: true,
    );
  }

  Future<bool> _uploadPresetToCloud(
    String uid,
    RsMonitorSyncedPreset preset, {
    String? dbUrl,
    String? idToken,
  }) async {
    final token = idToken ?? await _getFirebaseIdToken();
    final targetUrl = dbUrl ?? _resolvedDbUrl ?? _candidateDbUrls.first;
    final payload = <String, dynamic>{
      'colors': preset.colors.toJson(),
      'updatedAtMs': preset.updatedAtMs,
    };

    final resp = await _restRequest(
      'PUT',
      targetUrl,
      'user_preferences/$uid/rs_monitor_custom_preset',
      idToken: token,
      body: payload,
    );
    if (resp != null && resp.statusCode >= 200 && resp.statusCode < 300) {
      _resolvedDbUrl = targetUrl;
      return true;
    }

    final db = _getDatabaseForUrl(targetUrl);
    if (db != null) {
      try {
        await db
            .ref('user_preferences/$uid/rs_monitor_custom_preset')
            .set(payload)
            .timeout(const Duration(seconds: 6));
        _resolvedDbUrl = targetUrl;
        return true;
      } catch (_) {}
    }
    return false;
  }

  void _attachLiveListener(String uid, int gen, String dbUrl) {
    if (!_isActive(gen)) return;
    final db = _getDatabaseForUrl(dbUrl);
    if (db == null) return;

    _rtdbSubscription?.cancel();
    _rtdbSubscription =
        db.ref('user_preferences/$uid/rs_monitor_custom_preset').onValue.listen(
      (DatabaseEvent event) async {
        if (!_isActive(gen)) return;
        final remote = _parseRemotePreset(event.snapshot.value);
        if (remote == null) return;
        final merged = mergeByTimestamp(state.preset, remote);
        if (merged == null) return;
        if (state.preset == null ||
            merged.updatedAtMs > state.preset!.updatedAtMs ||
            merged != state.preset) {
          await _persistLocal(merged, uid: uid);
          if (!_isActive(gen)) return;
          state = state.copyWith(
            preset: merged,
            isSyncing: false,
            isSignedIn: true,
            statusMessage: AppL10n.pickSystem(
              'Mi Preset sincronizado entre dispositivos.',
              'My Preset synced across devices.',
            ),
          );
        }
      },
      onError: (_) {},
    );
  }

  Future<void> _syncBidirectionalWithCloud(
    String uid,
    int gen, {
    RsMonitorSyncedPreset? seedLocal,
  }) async {
    if (Firebase.apps.isEmpty) {
      state = state.copyWith(
        isSyncing: false,
        isSignedIn: true,
        statusMessage: AppL10n.pickSystem(
          'Guardado localmente.',
          'Saved locally.',
        ),
      );
      return;
    }

    state = state.copyWith(
      isSyncing: true,
      isSignedIn: true,
      clearStatus: true,
    );

    final local = seedLocal ?? await _loadLocal(uid: uid);
    if (!_isActive(gen)) return;

    final idToken = await _getFirebaseIdToken();
    if (!_isActive(gen)) return;

    final (resolvedUrl, remoteResp) =
        await _probeActiveDatabase(uid, idToken: idToken);
    if (!_isActive(gen)) return;

    if (remoteResp == null || resolvedUrl == null) {
      state = state.copyWith(
        preset: local ?? state.preset,
        isSyncing: false,
        statusMessage: AppL10n.pickSystem(
          'Sin conexión; se usa la copia local de Mi Preset.',
          'Offline; using local copy of My Preset.',
        ),
      );
      return;
    }

    if (remoteResp.statusCode == 401 || remoteResp.statusCode == 403) {
      state = state.copyWith(
        preset: local ?? state.preset,
        isSyncing: false,
        statusMessage: AppL10n.pickSystem(
          'Permiso denegado en Firebase Realtime Database.',
          'Permission denied in Firebase Realtime Database.',
        ),
      );
      return;
    }

    final remote = _parseRemotePreset(remoteResp.data);
    var merged = mergeByTimestamp(local, remote);

    if (local != null &&
        (remote == null || local.updatedAtMs > remote.updatedAtMs)) {
      final uploaded = await _uploadPresetToCloud(
        uid,
        local,
        dbUrl: resolvedUrl,
        idToken: idToken,
      );
      if (!_isActive(gen)) return;
      merged = local.copyWith(syncedToCloud: uploaded);
    }

    if (merged != null) {
      await _persistLocal(merged, uid: uid);
      if (!_isActive(gen)) return;
    }

    _attachLiveListener(uid, gen, resolvedUrl);
    state = state.copyWith(
      preset: merged ?? state.preset,
      clearPreset: merged == null && state.preset == null,
      isSyncing: false,
      isSignedIn: true,
      statusMessage: merged != null
          ? (merged.syncedToCloud
              ? AppL10n.pickSystem(
                  'Mi Preset sincronizado entre dispositivos.',
                  'My Preset synced across devices.',
                )
              : AppL10n.pickSystem(
                  'Guardado localmente (pendiente de red).',
                  'Saved locally (pending network).',
                ))
          : AppL10n.pickSystem(
              'Listo para sincronizar Mi Preset.',
              'Ready to sync My Preset.',
            ),
    );
  }

  /// Guarda los colores proporcionados como **Mi Preset** y los sincroniza con Firebase.
  Future<void> savePreset(
    RsMonitorCustomColors colors, {
    int? timestampMs,
  }) async {
    final uid = _resolveUid();
    final gen = _syncGeneration;
    final next = RsMonitorSyncedPreset(
      colors: colors,
      updatedAtMs: timestampMs ?? DateTime.now().millisecondsSinceEpoch,
      syncedToCloud: false,
    );

    await _persistLocal(next, uid: uid);
    if (!_isActive(gen)) return;

    state = state.copyWith(
      preset: next,
      isSyncing: uid != null && uid.isNotEmpty && Firebase.apps.isNotEmpty,
      isSignedIn: uid != null && uid.isNotEmpty,
      clearStatus: true,
    );

    if (uid == null || uid.isEmpty || Firebase.apps.isEmpty) {
      state = state.copyWith(
        isSyncing: false,
        statusMessage: uid == null || uid.isEmpty
            ? AppL10n.pickSystem(
                'Guardado en este dispositivo. Inicia sesión en Cuenta para sincronizar.',
                'Saved on this device. Sign in under Account to sync.',
              )
            : AppL10n.pickSystem('Guardado localmente.', 'Saved locally.'),
      );
      return;
    }

    final uploaded = await _uploadPresetToCloud(uid, next);
    if (!_isActive(gen)) return;
    final synced = next.copyWith(syncedToCloud: uploaded);
    await _persistLocal(synced, uid: uid);
    if (!_isActive(gen)) return;
    state = state.copyWith(
      preset: synced,
      isSyncing: false,
      statusMessage: uploaded
          ? AppL10n.pickSystem(
              'Mi Preset sincronizado entre dispositivos.',
              'My Preset synced across devices.',
            )
          : AppL10n.pickSystem(
              'Guardado localmente (pendiente de red).',
              'Saved locally (pending network).',
            ),
    );
  }

  /// Fuerza la sincronización con Firebase si existe una sesión activa.
  Future<void> syncNow() async {
    final uid = _resolveUid();
    if (uid == null || uid.isEmpty || Firebase.apps.isEmpty) return;
    await _syncBidirectionalWithCloud(uid, _syncGeneration);
  }
}

final rsMonitorSyncedPresetProvider =
    NotifierProvider<RsMonitorSyncedPresetNotifier, RsMonitorSyncedPresetState>(
  RsMonitorSyncedPresetNotifier.new,
);
