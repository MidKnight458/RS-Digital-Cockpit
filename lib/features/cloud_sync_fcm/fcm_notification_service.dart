import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/l10n/app_l10n.dart';

/// Handler de Segundo Plano de Nivel Superior para FCM Background.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

/// Fuente activa que alimenta el odómetro automático del vehículo.
enum OdometerSource {
  manual,
  gps,
  obdSpeed,
  ecuPid31,
  ecuAbsolute;

  String localizedBadge(AppL10n l10n) => switch (this) {
        OdometerSource.ecuAbsolute => 'ECU 01A6',
        OdometerSource.ecuPid31 => 'ECU 0131',
        OdometerSource.obdSpeed => 'OBD2',
        OdometerSource.gps => 'GPS',
        OdometerSource.manual => l10n.pick('MANUAL', 'MANUAL'),
      };
}

/// Estado reactivo de Notificaciones del Sistema + Seguimiento Automático de Kilometraje (Odómetro)
class FcmTopicsState {
  final bool
      maintenanceSubscribed; // clio_rs_maintenance (Alertas por kilometraje)
  final bool trackDaysSubscribed; // track_day_events
  final bool otaThemesSubscribed; // ota_gauge_themes

  // Seguimiento automático de kilometraje del vehículo (OBD-II ECU + GPS)
  final double vehicleOdometerKm;
  final double sessionDistanceKm;
  final OdometerSource odometerSource;
  final double lastOilServiceKm;
  final double lastSparkPlugsKm;
  final double lastTimingBeltKm;

  const FcmTopicsState({
    this.maintenanceSubscribed = true,
    this.trackDaysSubscribed = true,
    this.otaThemesSubscribed = false,
    this.vehicleOdometerKm = 148200.0,
    this.sessionDistanceKm = 0.0,
    this.odometerSource = OdometerSource.gps,
    this.lastOilServiceKm = 140000.0,
    this.lastSparkPlugsKm = 125000.0,
    this.lastTimingBeltKm = 100000.0,
  });

  // Intervalos oficiales Renault Sport Clio 172 (F4R 736)
  static const double kOilIntervalKm = 10000.0;
  static const double kSparkPlugIntervalKm = 30000.0;
  static const double kTimingBeltIntervalKm = 60000.0;

  double get kmUntilOilService =>
      (lastOilServiceKm + kOilIntervalKm) - vehicleOdometerKm;
  double get kmUntilSparkPlugs =>
      (lastSparkPlugsKm + kSparkPlugIntervalKm) - vehicleOdometerKm;
  double get kmUntilTimingBelt =>
      (lastTimingBeltKm + kTimingBeltIntervalKm) - vehicleOdometerKm;

  FcmTopicsState copyWith({
    bool? maintenanceSubscribed,
    bool? trackDaysSubscribed,
    bool? otaThemesSubscribed,
    double? vehicleOdometerKm,
    double? sessionDistanceKm,
    OdometerSource? odometerSource,
    double? lastOilServiceKm,
    double? lastSparkPlugsKm,
    double? lastTimingBeltKm,
  }) {
    return FcmTopicsState(
      maintenanceSubscribed:
          maintenanceSubscribed ?? this.maintenanceSubscribed,
      trackDaysSubscribed: trackDaysSubscribed ?? this.trackDaysSubscribed,
      otaThemesSubscribed: otaThemesSubscribed ?? this.otaThemesSubscribed,
      vehicleOdometerKm: vehicleOdometerKm ?? this.vehicleOdometerKm,
      sessionDistanceKm: sessionDistanceKm ?? this.sessionDistanceKm,
      odometerSource: odometerSource ?? this.odometerSource,
      lastOilServiceKm: lastOilServiceKm ?? this.lastOilServiceKm,
      lastSparkPlugsKm: lastSparkPlugsKm ?? this.lastSparkPlugsKm,
      lastTimingBeltKm: lastTimingBeltKm ?? this.lastTimingBeltKm,
    );
  }
}

/// Notifier que gestiona:
/// 1) Notificaciones nativas del sistema Android (sin banner interno duplicado).
/// 2) Cálculo automático de kilometraje en vivo (integración OBD2 / GPS) y disparo
///    automático de alertas de mantenimiento (Aceite, Bujías, Distribución + VVT).
class FcmTopicsNotifier extends Notifier<FcmTopicsState> {
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const String _prefOdometerKey = 'rs_vehicle_odometer_km';
  static const String _prefOdometerSourceKey = 'rs_vehicle_odometer_source';
  static const String _prefLastPid31Key = 'rs_ecu_last_pid31_km';
  static const String _prefLastOilKey = 'rs_service_last_oil_km';
  static const String _prefLastPlugsKey = 'rs_service_last_plugs_km';
  static const String _prefLastBeltKey = 'rs_service_last_belt_km';
  static const String _prefNotifiedPrefix = 'rs_maint_notified_';

  DateTime _lastPersistedAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastEcuAbsoluteSyncAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastObdSpeedDeltaAt = DateTime.fromMillisecondsSinceEpoch(0);
  double _lastPersistedOdometerKm = -1.0;
  final Set<String> _notifiedAlertsThisSession = <String>{};

  static const AndroidNotificationChannel _androidHudChannel =
      AndroidNotificationChannel(
    'clio_rs_hud_channel',
    'RS Digital Cockpit Alertas',
    description: 'Alertas de mantenimiento por kilometraje y eventos RS',
    importance: Importance.max,
  );

  @override
  FcmTopicsState build() {
    _initializeFcmAndOdometer();
    return const FcmTopicsState();
  }

  Future<void> _initializeFcmAndOdometer() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedOdo = prefs.getDouble(_prefOdometerKey);
      final savedSourceName = prefs.getString(_prefOdometerSourceKey);
      final savedOil = prefs.getDouble(_prefLastOilKey);
      final savedPlugs = prefs.getDouble(_prefLastPlugsKey);
      final savedBelt = prefs.getDouble(_prefLastBeltKey);
      final maintSub = prefs.getBool('fcm_topic_clio_rs_maintenance');
      final trackSub = prefs.getBool('fcm_topic_track_day_events');
      final otaSub = prefs.getBool('fcm_topic_ota_gauge_themes');

      final parsedSource = OdometerSource.values
              .where((s) => s.name == savedSourceName)
              .firstOrNull ??
          state.odometerSource;

      _lastPersistedOdometerKm = savedOdo ?? state.vehicleOdometerKm;

      state = state.copyWith(
        vehicleOdometerKm: savedOdo ?? state.vehicleOdometerKm,
        odometerSource: parsedSource,
        lastOilServiceKm: savedOil ?? state.lastOilServiceKm,
        lastSparkPlugsKm: savedPlugs ?? state.lastSparkPlugsKm,
        lastTimingBeltKm: savedBelt ?? state.lastTimingBeltKm,
        maintenanceSubscribed: maintSub ?? state.maintenanceSubscribed,
        trackDaysSubscribed: trackSub ?? state.trackDaysSubscribed,
        otaThemesSubscribed: otaSub ?? state.otaThemesSubscribed,
      );
    } catch (_) {}

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _localNotifications.initialize(
        const InitializationSettings(android: androidInit),
      );
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_androidHudChannel);
    } catch (_) {}

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (state.maintenanceSubscribed) {
        await messaging.subscribeToTopic('clio_rs_maintenance');
      }

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleIncomingRemoteMessage(initialMessage);
      }

      FirebaseMessaging.onMessage.listen(_handleIncomingRemoteMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleIncomingRemoteMessage);
    } catch (_) {}

    // Verificar al iniciar si algún mantenimiento ya venció o está próximo por kilometraje
    await _evaluateAutomaticMileageAlerts();
  }

  void _handleIncomingRemoteMessage(RemoteMessage message) {
    final title = message.notification?.title ?? 'RS DIGITAL COCKPIT';
    final body = message.notification?.body ??
        (message.data['body'] as String? ??
            AppL10n.pickSystem(
              'Nueva alerta recibida.',
              'New alert received.',
            ));
    final topic = message.from ?? 'clio_rs_maintenance';
    triggerSystemNotification(title: title, body: body, topic: topic);
  }

  /// Sincronización autoritativa desde PID OBD-II `01A6` (odómetro directo ECU).
  Future<void> syncOdometerFromEcuAbsolute(
    double ecuKm, {
    DateTime? now,
  }) async {
    if (ecuKm <= 0.0 || ecuKm >= 2000000.0) return;
    final ts = now ?? DateTime.now();
    _lastEcuAbsoluteSyncAt = ts;
    final delta = ecuKm - state.vehicleOdometerKm;
    final nextSession = delta > 0 && delta <= 50.0
        ? state.sessionDistanceKm + delta
        : state.sessionDistanceKm;

    state = state.copyWith(
      vehicleOdometerKm: ecuKm,
      sessionDistanceKm: nextSession,
      odometerSource: OdometerSource.ecuAbsolute,
    );
    await flushOdometerPersistence();
    await _evaluateAutomaticMileageAlerts();
  }

  /// Integra el avance reportado por PID OBD-II `0131` (km desde borrado de códigos DTC).
  Future<void> ingestEcuDistanceSinceClearKm(
    int pid31Km, {
    DateTime? now,
  }) async {
    if (pid31Km < 0 || pid31Km > 65535) return;
    final ts = now ?? DateTime.now();
    if (ts.difference(_lastEcuAbsoluteSyncAt).inSeconds < 120) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final prev = prefs.getInt(_prefLastPid31Key);
      await prefs.setInt(_prefLastPid31Key, pid31Km);
      if (prev != null && pid31Km > prev && (pid31Km - prev) <= 500) {
        final deltaKm = (pid31Km - prev).toDouble();
        final nextOdo = state.vehicleOdometerKm + deltaKm;
        final nextSession = state.sessionDistanceKm + deltaKm;
        state = state.copyWith(
          vehicleOdometerKm: nextOdo,
          sessionDistanceKm: nextSession,
          odometerSource: OdometerSource.ecuPid31,
        );
        await flushOdometerPersistence();
        await _evaluateAutomaticMileageAlerts();
      }
    } catch (_) {}
  }

  /// Suma automáticamente los kilómetros recorridos (provenientes de OBD2 o GPS real)
  /// sin duplicar conteo entre fuentes y persiste de forma continua.
  Future<void> addDrivenDistanceKm(
    double deltaKm, {
    OdometerSource source = OdometerSource.gps,
    DateTime? now,
  }) async {
    if (deltaKm <= 0.0 || deltaKm > 5.0) {
      return; // Descartar saltos GPS imposibles
    }
    final ts = now ?? DateTime.now();
    if (source != OdometerSource.ecuAbsolute &&
        ts.difference(_lastEcuAbsoluteSyncAt).inSeconds < 120) {
      return; // Priorizar odómetro absoluto directo de ECU
    }
    if (source == OdometerSource.gps &&
        ts.difference(_lastObdSpeedDeltaAt).inSeconds < 5) {
      return; // Evitar doble conteo cuando OBD2 está reportando velocidad
    }
    if (source == OdometerSource.obdSpeed) {
      _lastObdSpeedDeltaAt = ts;
    }

    final nextOdo = state.vehicleOdometerKm + deltaKm;
    final nextSession = state.sessionDistanceKm + deltaKm;

    state = state.copyWith(
      vehicleOdometerKm: nextOdo,
      sessionDistanceKm: nextSession,
      odometerSource: source,
    );

    if (ts.difference(_lastPersistedAt).inSeconds >= 5 ||
        _lastPersistedOdometerKm < 0 ||
        (nextOdo - _lastPersistedOdometerKm).abs() >= 0.1) {
      _lastPersistedAt = ts;
      await flushOdometerPersistence();
      await _evaluateAutomaticMileageAlerts();
    }
  }

  /// Guarda inmediatamente el odómetro y la fuente en SharedPreferences (ej. al pausar app).
  Future<void> flushOdometerPersistence() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefOdometerKey, state.vehicleOdometerKm);
      await prefs.setString(_prefOdometerSourceKey, state.odometerSource.name);
      _lastPersistedOdometerKm = state.vehicleOdometerKm;
    } catch (_) {}
  }

  /// Permite al usuario sincronizar su kilometraje actual del tablero físico del Clio
  Future<void> updateVehicleOdometerKm(double exactKm) async {
    if (exactKm < 0) return;
    state = state.copyWith(
      vehicleOdometerKm: exactKm,
      odometerSource: OdometerSource.manual,
    );
    await flushOdometerPersistence();
    await _evaluateAutomaticMileageAlerts();
  }

  /// Marca un servicio como realizado hoy en el kilometraje actual (reinicia su contador)
  Future<void> markServiceCompleted(String serviceType) =>
      markServiceCompletedAtKm(serviceType, state.vehicleOdometerKm);

  /// Marca un servicio como realizado en un kilometraje específico (usado también desde Garage)
  Future<void> markServiceCompletedAtKm(
    String serviceType,
    double serviceKm,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    switch (serviceType) {
      case 'oil':
        state = state.copyWith(lastOilServiceKm: serviceKm);
        await prefs.setDouble(_prefLastOilKey, serviceKm);
        await prefs.remove('${_prefNotifiedPrefix}oil');
        _notifiedAlertsThisSession.remove('oil');
      case 'plugs':
        state = state.copyWith(lastSparkPlugsKm: serviceKm);
        await prefs.setDouble(_prefLastPlugsKey, serviceKm);
        await prefs.remove('${_prefNotifiedPrefix}plugs');
        _notifiedAlertsThisSession.remove('plugs');
      case 'belt':
        state = state.copyWith(lastTimingBeltKm: serviceKm);
        await prefs.setDouble(_prefLastBeltKey, serviceKm);
        await prefs.remove('${_prefNotifiedPrefix}belt');
        _notifiedAlertsThisSession.remove('belt');
    }
  }

  /// Evalúa automáticamente si el kilometraje actual alcanzó algún umbral de servicio
  /// (vencido <= 0 km o próximo <= 500 km) y dispara la notificación nativa del sistema Android.
  Future<void> _evaluateAutomaticMileageAlerts() async {
    if (!state.maintenanceSubscribed) return;

    final checks = <({String id, String name, double remaining})>[
      (
        id: 'oil',
        name: AppL10n.pickSystem(
          'Cambio de Aceite 5W40 Sintético',
          '5W40 Synthetic Oil Change',
        ),
        remaining: state.kmUntilOilService,
      ),
      (
        id: 'plugs',
        name: AppL10n.pickSystem(
          'Bujías NGK PFR6E-10 y Filtros',
          'NGK PFR6E-10 Spark Plugs & Filters',
        ),
        remaining: state.kmUntilSparkPlugs,
      ),
      (
        id: 'belt',
        name: AppL10n.pickSystem(
          'Kit de Distribución y Polea VVT F4R',
          'Timing Belt Kit & VVT Pulley',
        ),
        remaining: state.kmUntilTimingBelt,
      ),
    ];

    try {
      final prefs = await SharedPreferences.getInstance();
      for (final check in checks) {
        if (check.remaining <= 500.0) {
          final bucket = check.remaining <= 0 ? 'due' : 'soon';
          final alertKey = '${check.id}_$bucket';
          if (_notifiedAlertsThisSession.contains(alertKey)) continue;
          final alreadySentKm =
              prefs.getDouble('$_prefNotifiedPrefix$alertKey');
          // Evitar repetir la misma alerta hasta que recorra otros 250 km
          if (alreadySentKm != null &&
              (state.vehicleOdometerKm - alreadySentKm).abs() < 250.0) {
            continue;
          }

          _notifiedAlertsThisSession.add(alertKey);
          await prefs.setDouble(
            '$_prefNotifiedPrefix$alertKey',
            state.vehicleOdometerKm,
          );

          final body = check.remaining <= 0
              ? AppL10n.pickSystem(
                  'Kilometraje actual: ${state.vehicleOdometerKm.round()} km. ${check.name} vencido por ${check.remaining.abs().round()} km.',
                  'Current mileage: ${state.vehicleOdometerKm.round()} km. ${check.name} overdue by ${check.remaining.abs().round()} km.',
                )
              : AppL10n.pickSystem(
                  'Kilometraje actual: ${state.vehicleOdometerKm.round()} km. Faltan ${check.remaining.round()} km para ${check.name}.',
                  'Current mileage: ${state.vehicleOdometerKm.round()} km. ${check.remaining.round()} km left for ${check.name}.',
                );

          await triggerSystemNotification(
            title: check.remaining <= 0
                ? AppL10n.pickSystem(
                    'SERVICIO REQUERIDO (${state.vehicleOdometerKm.round()} KM)',
                    'SERVICE DUE (${state.vehicleOdometerKm.round()} KM)',
                  )
                : AppL10n.pickSystem(
                    'PRÓXIMO MANTENIMIENTO',
                    'UPCOMING MAINTENANCE',
                  ),
            body: body,
            topic: 'clio_rs_maintenance',
          );
        }
      }
    } catch (_) {}
  }

  /// Suscribe o desuscribe un canal FCM y envía notificación del sistema
  Future<void> toggleTopic(String topicName, bool subscribe) async {
    switch (topicName) {
      case 'clio_rs_maintenance':
        state = state.copyWith(maintenanceSubscribed: subscribe);
      case 'track_day_events':
        state = state.copyWith(trackDaysSubscribed: subscribe);
      case 'ota_gauge_themes':
        state = state.copyWith(otaThemesSubscribed: subscribe);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('fcm_topic_$topicName', subscribe);
      if (subscribe) {
        await FirebaseMessaging.instance.subscribeToTopic(topicName);
      } else {
        await FirebaseMessaging.instance.unsubscribeFromTopic(topicName);
      }
    } catch (_) {}
  }

  /// Dispara ÚNICAMENTE la notificación nativa del sistema Android (sin banner interno en la app).
  Future<void> triggerSystemNotification({
    required String title,
    required String body,
    required String topic,
  }) async {
    try {
      await _localNotifications.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _androidHudChannel.id,
            _androidHudChannel.name,
            channelDescription: _androidHudChannel.description,
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
      );
    } catch (_) {}
  }

  /// Alias retrocompatible para llamadas existentes -> dispara únicamente notificación del sistema
  Future<void> triggerSimulatedHudPush({
    required String title,
    required String body,
    required String topic,
  }) {
    return triggerSystemNotification(title: title, body: body, topic: topic);
  }
}

final fcmTopicsProvider = NotifierProvider<FcmTopicsNotifier, FcmTopicsState>(
  FcmTopicsNotifier.new,
);
