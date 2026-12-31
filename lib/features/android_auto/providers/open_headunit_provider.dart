import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/theme_provider.dart';
import '../../settings/providers/app_settings_provider.dart';
import '../models/open_headunit_models.dart';

/// Controlador de integración externa con Open Headunit (`com.andrerinas.headunitrevived`).
class OpenHeadunitNotifier extends Notifier<OpenHeadunitState> {
  static const MethodChannel _channel =
      MethodChannel('com.rs.digital.cockpit/open_headunit');
  static const String actionPrefix = 'com.andrerinas.openheadunit.';

  static const String actionConnect = '${actionPrefix}ACTION_CONNECT';
  static const String actionDisconnect = '${actionPrefix}ACTION_DISCONNECT';
  static const String actionStopService = '${actionPrefix}ACTION_STOP_SERVICE';
  static const String actionRaiseProjection =
      '${actionPrefix}ACTION_RAISE_PROJECTION';
  static const String actionStartWireless =
      '${actionPrefix}ACTION_START_WIRELESS';
  static const String actionStopWireless =
      '${actionPrefix}ACTION_STOP_WIRELESS';
  static const String actionStartWirelessScan =
      '${actionPrefix}ACTION_START_WIRELESS_SCAN';
  static const String actionNativeAaPoke =
      '${actionPrefix}ACTION_NATIVE_AA_POKE';
  static const String actionCheckUsb = '${actionPrefix}ACTION_CHECK_USB';
  static const String actionStartSelfMode =
      '${actionPrefix}ACTION_START_SELF_MODE';
  static const String actionRestartAudio =
      '${actionPrefix}ACTION_RESTART_AUDIO';
  static const String actionSetNightMode =
      '${actionPrefix}ACTION_SET_NIGHT_MODE';
  static const String actionQueryState = '${actionPrefix}ACTION_QUERY_STATE';

  bool _disposed = false;
  bool _didAutoBackgroundConnect = false;
  String? _lastSyncedNightMode;

  @override
  OpenHeadunitState build() {
    _disposed = false;
    _channel.setMethodCallHandler(_handleNativeCallback);
    ref.onDispose(() {
      _disposed = true;
      _channel.setMethodCallHandler(null);
    });
    Future<void>.microtask(refreshStatus);
    return const OpenHeadunitState();
  }

  Future<dynamic> _handleNativeCallback(MethodCall call) async {
    if (_disposed) return null;
    final args = call.arguments;
    if (args is! Map) return null;
    switch (call.method) {
      case 'onSessionState':
        ingestSessionMap(args);
        break;
      case 'onNavigationUpdate':
        ingestNavigationMap(args);
        break;
      case 'onCallState':
        ingestCallMap(args);
        break;
    }
    return null;
  }

  void ingestCallMap(Map<dynamic, dynamic> raw) {
    if (_disposed || raw.isEmpty) return;
    final prev = state.callState;
    final next = OpenHeadunitCallState.fromChannelMap(raw);
    final isNewCall = next.active &&
        (!prev.active ||
            next.caller != prev.caller ||
            (next.ringing && !prev.ringing));
    state = state.copyWith(
      callState: next,
      callBannerDismissed:
          !next.active || isNewCall ? false : state.callBannerDismissed,
    );
  }

  void dismissCallBanner() {
    if (_disposed) return;
    state = state.copyWith(callBannerDismissed: true);
  }

  void ingestSessionMap(Map<dynamic, dynamic> raw) {
    if (_disposed || raw.isEmpty) return;
    final nextSession = OpenHeadunitSessionState.fromChannelMap(raw);
    if (nextSession.receivedAtMs > 0 &&
        state.session.receivedAtMs > 0 &&
        nextSession.receivedAtMs < state.session.receivedAtMs) {
      return;
    }
    state = state.copyWith(session: nextSession);
  }

  void ingestNavigationMap(Map<dynamic, dynamic> raw) {
    if (_disposed || raw.isEmpty) return;
    final prev = state.navigation;
    final next = OpenHeadunitNavGuidance.fromChannelMap(raw);
    final isNewManeuver = next.road != prev.road ||
        next.actionText != prev.actionText ||
        next.nextEventType != prev.nextEventType ||
        next.destination != prev.destination;
    state = state.copyWith(
      navigation: next,
      navBannerDismissed: isNewManeuver ? false : state.navBannerDismissed,
    );
  }

  void dismissNavBanner() {
    if (_disposed) return;
    state = state.copyWith(navBannerDismissed: true);
  }

  void clearNavigationGuidance() {
    if (_disposed) return;
    state = state.copyWith(
      navigation: const OpenHeadunitNavGuidance(),
      navBannerDismissed: false,
    );
  }

  Future<void> setMediaKeyBridgeEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>(
        'setMediaKeyBridgeEnabled',
        <String, dynamic>{'enabled': enabled},
      );
    } catch (_) {}
  }

  Future<void> refreshStatus({bool queryLiveState = true}) async {
    if (_disposed) return;
    state = state.copyWith(isLoading: true);
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getStatus',
      );
      if (_disposed) return;
      if (raw == null) {
        state = state.copyWith(isLoading: false);
        return;
      }

      final installed = (raw['installed'] as bool?) ?? false;
      final versionRaw = (raw['versionName'] as String?)?.trim();
      final zlinkDetected = (raw['zlinkDetected'] as bool?) ?? false;
      final sessionRaw = raw['session'];
      final navRaw = raw['navigation'];
      final callRaw = raw['call'];

      var nextState = state.copyWith(
        isInstalled: installed,
        installedVersion:
            (versionRaw != null && versionRaw.isNotEmpty) ? versionRaw : null,
        clearVersion: versionRaw == null || versionRaw.isEmpty,
        zlinkDetected: zlinkDetected,
        isLoading: false,
      );

      if (sessionRaw is Map && sessionRaw.isNotEmpty) {
        final parsed = OpenHeadunitSessionState.fromChannelMap(sessionRaw);
        if (parsed.receivedAtMs >= nextState.session.receivedAtMs) {
          nextState = nextState.copyWith(session: parsed);
        }
      }
      if (navRaw is Map && navRaw.isNotEmpty) {
        final parsedNav = OpenHeadunitNavGuidance.fromChannelMap(navRaw);
        if (parsedNav.receivedAtMs >= nextState.navigation.receivedAtMs) {
          nextState = nextState.copyWith(navigation: parsedNav);
        }
      }
      if (callRaw is Map && callRaw.isNotEmpty) {
        final parsedCall = OpenHeadunitCallState.fromChannelMap(callRaw);
        if (parsedCall.receivedAtMs >= nextState.callState.receivedAtMs) {
          nextState = nextState.copyWith(callState: parsedCall);
        }
      }

      state = nextState;

      final ohuSettings = ref.read(appSettingsProvider).openHeadunit;
      await setMediaKeyBridgeEnabled(ohuSettings.enableMediaKeyBridge);

      if (installed && queryLiveState && !_disposed) {
        await _queryLiveStateSilently();
      }

      if (installed &&
          !state.session.isActive &&
          ohuSettings.autoConnectBackground &&
          !_didAutoBackgroundConnect &&
          !_disposed) {
        _didAutoBackgroundConnect = true;
        await connectInBackground();
      }
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<void> _queryLiveStateSilently() async {
    try {
      final resp = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'sendCommand',
        <String, dynamic>{'action': actionQueryState},
      );
      if (_disposed || resp == null) return;
      final replyJson = resp['replyJson'] as String?;
      if (replyJson == null || replyJson.trim().isEmpty) return;
      final decoded = jsonDecode(replyJson);
      if (decoded is! Map) return;
      final rawState = (decoded['state'] as String?) ??
          (decoded['session_state'] as String?);
      final connectedFlag = decoded['connected'] == true;
      final wirelessFlag = decoded['wireless'] == true;
      if ((rawState == null || rawState.trim().isEmpty) && !connectedFlag) {
        return;
      }

      var phase = OpenHeadunitSessionPhase.fromWire(rawState);
      if (connectedFlag && phase == OpenHeadunitSessionPhase.disconnected) {
        final lowerRaw = (rawState ?? '').toLowerCase();
        phase = lowerRaw.contains('transportstarted')
            ? OpenHeadunitSessionPhase.projecting
            : OpenHeadunitSessionPhase.connected;
      }
      var transport = OpenHeadunitTransport.fromWire(
        decoded['transport'] as String?,
      );
      if (transport == OpenHeadunitTransport.unknown && wirelessFlag) {
        transport = OpenHeadunitTransport.wifi;
      }

      final parsed = OpenHeadunitSessionState(
        phase: phase,
        transport: transport,
        reason: ((decoded['reason'] as String?) ?? '').trim(),
        uptimeMs:
            ((decoded['uptime_ms'] as num?)?.toInt() ?? 0).clamp(0, 1 << 50),
        receivedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      // No sobrescribir si acaba de llegar un broadcast más reciente mientras respondía.
      if (state.session.receivedAtMs <= parsed.receivedAtMs) {
        state = state.copyWith(session: parsed);
      }
    } catch (_) {}
  }

  Future<bool> _sendCommand(
    String action, {
    Map<String, dynamic>? extras,
    String? successFeedback,
    String? failureFeedback,
    bool updateBusy = true,
  }) async {
    if (_disposed) return false;
    if (updateBusy) {
      state = state.copyWith(isSendingCommand: true, clearFeedback: true);
    }
    try {
      final resp = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'sendCommand',
        <String, dynamic>{
          'action': action,
          if (extras != null && extras.isNotEmpty) 'extras': extras,
        },
      );
      if (_disposed) return false;
      final sent = (resp?['sent'] as bool?) ?? false;
      final ok = sent && ((resp?['ok'] as bool?) ?? false);
      final error = (resp?['error'] as String?)?.trim();
      state = state.copyWith(
        isSendingCommand: updateBusy ? false : state.isSendingCommand,
        lastFeedback: ok
            ? (successFeedback ?? state.lastFeedback)
            : (failureFeedback ??
                (error != null && error.isNotEmpty ? error : null)),
      );
      return ok;
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isSendingCommand: updateBusy ? false : state.isSendingCommand,
          lastFeedback: failureFeedback,
        );
      }
      return false;
    }
  }

  Future<bool> connect({String? target, bool noUi = false}) async {
    final extras = classifyOpenHeadunitConnectTarget(target ?? '');
    if (noUi) {
      extras['no_ui'] = true;
    }
    return _sendCommand(
      actionConnect,
      extras: extras,
      successFeedback: AppL10n.pickSystem(
        'Solicitud de conexión enviada a Open Headunit.',
        'Connection request sent to Open Headunit.',
      ),
      failureFeedback: AppL10n.pickSystem(
        'No se pudo enviar la orden de conexión.',
        'Could not send connect command.',
      ),
    );
  }

  Future<bool> startWireless() => _sendCommand(
        actionStartWireless,
        successFeedback: AppL10n.pickSystem(
          'Modo inalámbrico armado en Open Headunit.',
          'Wireless mode armed in Open Headunit.',
        ),
        failureFeedback: AppL10n.pickSystem(
          'No se pudo iniciar el modo inalámbrico.',
          'Could not start wireless mode.',
        ),
      );

  Future<bool> stopWireless() => _sendCommand(
        actionStopWireless,
        successFeedback: AppL10n.pickSystem(
          'Modo inalámbrico detenido.',
          'Wireless mode stopped.',
        ),
      );

  Future<bool> wakePhone({String? target}) {
    final extras = classifyOpenHeadunitConnectTarget(target ?? '');
    extras.remove('ip');
    return _sendCommand(
      actionNativeAaPoke,
      extras: extras,
      successFeedback: AppL10n.pickSystem(
        'Despertando teléfono vía Native AA.',
        'Waking phone via Native AA.',
      ),
      failureFeedback: AppL10n.pickSystem(
        'No se pudo despertar el teléfono.',
        'Could not wake phone.',
      ),
    );
  }

  Future<bool> checkUsb() => _sendCommand(
        actionCheckUsb,
        successFeedback: AppL10n.pickSystem(
          'Comprobando conexión USB de Android Auto.',
          'Checking Android Auto USB connection.',
        ),
        failureFeedback: AppL10n.pickSystem(
          'No se pudo comprobar el puerto USB.',
          'Could not check USB port.',
        ),
      );

  Future<bool> startSelfMode() => _sendCommand(
        actionStartSelfMode,
        successFeedback: AppL10n.pickSystem(
          'Iniciando Self-Mode en Open Headunit.',
          'Starting Open Headunit Self-Mode.',
        ),
        failureFeedback: AppL10n.pickSystem(
          'No se pudo iniciar Self-Mode.',
          'Could not start Self-Mode.',
        ),
      );

  Future<bool> connectInBackground({String? target}) {
    final effectiveTarget =
        (target ?? ref.read(appSettingsProvider).openHeadunit.defaultTargetHost)
            .trim();
    return connect(target: effectiveTarget, noUi: true);
  }

  Future<bool> raiseProjection({bool? splitScreen}) async {
    final useSplit = splitScreen ??
        ref.read(appSettingsProvider).openHeadunit.launchSplitScreenByDefault;
    if (useSplit) {
      return launchOpenHeadunit(splitScreen: true);
    }
    if (!state.session.isActive) {
      await _queryLiveStateSilently();
    }
    if (state.session.isActive) {
      final raised = await _sendCommand(
        actionRaiseProjection,
        successFeedback: AppL10n.pickSystem(
          'Trayendo proyección de Android Auto al frente.',
          'Bringing Android Auto projection to front.',
        ),
      );
      if (raised) return true;
    }
    return launchOpenHeadunit(splitScreen: false);
  }

  Future<bool> disconnect() => _sendCommand(
        actionDisconnect,
        successFeedback: AppL10n.pickSystem(
          'Sesión de Android Auto desconectada.',
          'Android Auto session disconnected.',
        ),
        failureFeedback: AppL10n.pickSystem(
          'No se pudo desconectar la sesión.',
          'Could not disconnect session.',
        ),
      );

  Future<bool> stopService() => _sendCommand(
        actionStopService,
        successFeedback: AppL10n.pickSystem(
          'Servicio de Open Headunit detenido.',
          'Open Headunit service stopped.',
        ),
      );

  Future<bool> restartAudio() => _sendCommand(
        actionRestartAudio,
        successFeedback: AppL10n.pickSystem(
          'Reiniciando audio de Android Auto.',
          'Restarting Android Auto audio.',
        ),
        failureFeedback: AppL10n.pickSystem(
          'No se pudo reiniciar el audio.',
          'Could not restart audio.',
        ),
      );

  Future<bool> syncNightMode(
    ThemeMode mode, {
    bool silent = false,
  }) async {
    final wire = resolveOpenHeadunitNightMode(mode);
    final ok = await _sendCommand(
      actionSetNightMode,
      extras: <String, dynamic>{'state': wire},
      updateBusy: !silent,
      successFeedback: silent
          ? null
          : AppL10n.pickSystem(
              'Tema sincronizado con Open Headunit ($wire).',
              'Theme synced to Open Headunit ($wire).',
            ),
      failureFeedback: silent
          ? null
          : AppL10n.pickSystem(
              'No se pudo sincronizar el tema.',
              'Could not sync theme.',
            ),
    );
    if (ok) {
      _lastSyncedNightMode = wire;
    }
    return ok;
  }

  Future<bool> launchOpenHeadunit({bool? splitScreen}) async {
    final useSplit = splitScreen ??
        ref.read(appSettingsProvider).openHeadunit.launchSplitScreenByDefault;
    try {
      final launched = await _channel.invokeMethod<bool>(
            'launchApp',
            <String, dynamic>{'splitScreen': useSplit},
          ) ??
          false;
      if (!_disposed && !launched) {
        state = state.copyWith(
          lastFeedback: AppL10n.pickSystem(
            'No se pudo abrir Open Headunit.',
            'Could not launch Open Headunit.',
          ),
        );
      }
      return launched;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openDownloadPage() async {
    try {
      return await _channel.invokeMethod<bool>('openReleasesPage') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> sendMediaKey(String command) async {
    try {
      return await _channel.invokeMethod<bool>(
            'sendMediaKey',
            <String, dynamic>{'command': command},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> sendAaKey(String key) async {
    try {
      return await _channel.invokeMethod<bool>(
            'sendAaKey',
            <String, dynamic>{'key': key},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> triggerVoiceAssistant() => sendAaKey('voice_assist');

  Future<bool> answerCall() => sendAaKey('call_answer');

  Future<bool> endCall() => sendAaKey('call_end');

  Future<bool> navigateToDestination({
    required double lat,
    required double lng,
    String? label,
  }) async {
    try {
      return await _channel.invokeMethod<bool>(
            'navigateToDestination',
            <String, dynamic>{
              'lat': lat,
              'lng': lng,
              if (label != null && label.trim().isNotEmpty)
                'label': label.trim(),
            },
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  String? get lastSyncedNightMode => _lastSyncedNightMode;
}

final openHeadunitProvider =
    NotifierProvider<OpenHeadunitNotifier, OpenHeadunitState>(
  OpenHeadunitNotifier.new,
);

String? _lastAutoNightWire;

/// Sincroniza automáticamente modo día/noche y puente de teclas multimedia con Open Headunit.
final openHeadunitNightModeSyncProvider = Provider<void>((ref) {
  final themeMode = ref.watch(themeModeProvider);
  final autoSyncNight = ref.watch(
    appSettingsProvider.select((s) => s.openHeadunit.autoSyncNightMode),
  );
  final bridgeEnabled = ref.watch(
    appSettingsProvider.select((s) => s.openHeadunit.enableMediaKeyBridge),
  );
  final isInstalled = ref.watch(
    openHeadunitProvider.select((s) => s.isInstalled),
  );
  final notifier = ref.read(openHeadunitProvider.notifier);

  Future<void>.microtask(() async {
    await notifier.setMediaKeyBridgeEnabled(bridgeEnabled);
    if (!isInstalled || !autoSyncNight) return;
    final wire = resolveOpenHeadunitNightMode(themeMode);
    if (_lastAutoNightWire == wire) return;
    final ok = await notifier.syncNightMode(themeMode, silent: true);
    if (ok) {
      _lastAutoNightWire = wire;
    }
  });
});
