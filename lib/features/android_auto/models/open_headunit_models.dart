import 'package:flutter/material.dart';
import '../../../core/l10n/app_l10n.dart';

/// Estado de sesión reportado por Open Headunit (`SESSION_STATE`).
enum OpenHeadunitSessionPhase {
  disconnected,
  connecting,
  connected,
  projecting,
  failed;

  static OpenHeadunitSessionPhase fromWire(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'connecting' || 'discovering' => OpenHeadunitSessionPhase.connecting,
      'connected' || 'sslhandshake' => OpenHeadunitSessionPhase.connected,
      'projecting' || 'transportstarted' => OpenHeadunitSessionPhase.projecting,
      'failed' || 'error' => OpenHeadunitSessionPhase.failed,
      _ => OpenHeadunitSessionPhase.disconnected,
    };
  }

  String localizedLabel(AppL10n l10n) => switch (this) {
        OpenHeadunitSessionPhase.disconnected =>
          l10n.pick('EN ESPERA', 'STANDBY'),
        OpenHeadunitSessionPhase.connecting =>
          l10n.pick('CONECTANDO', 'CONNECTING'),
        OpenHeadunitSessionPhase.connected =>
          l10n.pick('CONECTADO', 'CONNECTED'),
        OpenHeadunitSessionPhase.projecting =>
          l10n.pick('PROYECTANDO', 'PROJECTING'),
        OpenHeadunitSessionPhase.failed => l10n.pick('ERROR', 'ERROR'),
      };
}

/// Transporte físico o inalámbrico activo reportado por Open Headunit.
enum OpenHeadunitTransport {
  usb,
  wifi,
  self,
  unknown;

  static OpenHeadunitTransport fromWire(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      'usb' => OpenHeadunitTransport.usb,
      'wifi' || 'wireless' => OpenHeadunitTransport.wifi,
      'self' || 'selfmode' || 'loopback' => OpenHeadunitTransport.self,
      _ => OpenHeadunitTransport.unknown,
    };
  }

  String localizedLabel(AppL10n l10n) => switch (this) {
        OpenHeadunitTransport.usb => 'USB',
        OpenHeadunitTransport.wifi => 'WI-FI',
        OpenHeadunitTransport.self => 'SELF',
        OpenHeadunitTransport.unknown => l10n.pick('AUTO', 'AUTO'),
      };
}

/// Instantánea inmutable de la sesión actual de Android Auto.
@immutable
class OpenHeadunitSessionState {
  final OpenHeadunitSessionPhase phase;
  final OpenHeadunitTransport transport;
  final String reason;
  final int uptimeMs;
  final int receivedAtMs;

  const OpenHeadunitSessionState({
    this.phase = OpenHeadunitSessionPhase.disconnected,
    this.transport = OpenHeadunitTransport.unknown,
    this.reason = '',
    this.uptimeMs = 0,
    this.receivedAtMs = 0,
  });

  bool get isActive =>
      phase == OpenHeadunitSessionPhase.connected ||
      phase == OpenHeadunitSessionPhase.projecting;

  bool get isProjecting => phase == OpenHeadunitSessionPhase.projecting;

  String get formattedUptime {
    if (uptimeMs <= 0) return '00:00';
    final totalSec = uptimeMs ~/ 1000;
    final hours = totalSec ~/ 3600;
    final mins = (totalSec % 3600) ~/ 60;
    final secs = totalSec % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${mins.toString().padLeft(2, '0')}:'
          '${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  OpenHeadunitSessionState copyWith({
    OpenHeadunitSessionPhase? phase,
    OpenHeadunitTransport? transport,
    String? reason,
    int? uptimeMs,
    int? receivedAtMs,
  }) {
    return OpenHeadunitSessionState(
      phase: phase ?? this.phase,
      transport: transport ?? this.transport,
      reason: reason ?? this.reason,
      uptimeMs: uptimeMs ?? this.uptimeMs,
      receivedAtMs: receivedAtMs ?? this.receivedAtMs,
    );
  }

  factory OpenHeadunitSessionState.fromChannelMap(Map<dynamic, dynamic> raw) {
    final rawState =
        (raw['state'] as String?) ?? (raw['session_state'] as String?);
    return OpenHeadunitSessionState(
      phase: OpenHeadunitSessionPhase.fromWire(rawState),
      transport: OpenHeadunitTransport.fromWire(raw['transport'] as String?),
      reason: ((raw['reason'] as String?) ?? '').trim(),
      uptimeMs: ((raw['uptime_ms'] as num?)?.toInt() ?? 0).clamp(0, 1 << 50),
      receivedAtMs: (raw['receivedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is OpenHeadunitSessionState &&
        other.phase == phase &&
        other.transport == transport &&
        other.reason == reason &&
        other.uptimeMs == uptimeMs &&
        other.receivedAtMs == receivedAtMs;
  }

  @override
  int get hashCode =>
      Object.hash(phase, transport, reason, uptimeMs, receivedAtMs);
}

/// Guía de navegación paso a paso recibida vía `NAVIGATION_UPDATE`.
@immutable
class OpenHeadunitNavGuidance {
  final int distanceMeters;
  final int timeSeconds;
  final String road;
  final String currentRoad;
  final String destination;
  final int nextEventType;
  final String actionText;
  final int turnSide;
  final int turnNumber;
  final int turnAngle;
  final int totalDistanceMeters;
  final int totalTimeSeconds;
  final String estimatedArrival;
  final int receivedAtMs;

  const OpenHeadunitNavGuidance({
    this.distanceMeters = -1,
    this.timeSeconds = -1,
    this.road = '',
    this.currentRoad = '',
    this.destination = '',
    this.nextEventType = 0,
    this.actionText = '',
    this.turnSide = 3,
    this.turnNumber = -1,
    this.turnAngle = -1,
    this.totalDistanceMeters = -1,
    this.totalTimeSeconds = -1,
    this.estimatedArrival = '',
    this.receivedAtMs = 0,
  });

  bool get hasActiveGuidance =>
      road.isNotEmpty ||
      actionText.isNotEmpty ||
      destination.isNotEmpty ||
      distanceMeters >= 0;

  static String formatDistance(int meters) {
    if (meters < 0) return '';
    if (meters < 1000) return '$meters m';
    return '${(meters / 1000.0).toStringAsFixed(1)} km';
  }

  String get formattedNextDistance => formatDistance(distanceMeters);

  String get formattedNextTime {
    if (timeSeconds < 0) return '';
    if (timeSeconds < 60) return '$timeSeconds s';
    final mins = timeSeconds ~/ 60;
    final secs = timeSeconds % 60;
    return secs > 0 ? '$mins min $secs s' : '$mins min';
  }

  String get formattedTotalDistance => formatDistance(totalDistanceMeters);

  String get formattedRemainingTime {
    if (totalTimeSeconds >= 0) {
      final totalMins = (totalTimeSeconds / 60.0).round();
      if (totalMins < 60) {
        return '${totalMins.clamp(1, 59)} min';
      }
      final hours = totalMins ~/ 60;
      final mins = totalMins % 60;
      return mins > 0 ? '$hours h $mins min' : '$hours h';
    }
    return estimatedArrival;
  }

  IconData get maneuverIcon {
    final isLeft = turnSide == 1;
    final isRight = turnSide == 2;
    return switch (nextEventType) {
      1 => Icons.navigation_rounded,
      3 => isLeft
          ? Icons.turn_slight_left_rounded
          : (isRight
              ? Icons.turn_slight_right_rounded
              : Icons.straight_rounded),
      4 => isLeft
          ? Icons.turn_left_rounded
          : (isRight ? Icons.turn_right_rounded : Icons.navigation_rounded),
      5 => isLeft
          ? Icons.turn_sharp_left_rounded
          : (isRight
              ? Icons.turn_sharp_right_rounded
              : Icons.navigation_rounded),
      6 => isRight ? Icons.u_turn_right_rounded : Icons.u_turn_left_rounded,
      7 || 8 => isLeft
          ? Icons.ramp_left_rounded
          : (isRight ? Icons.ramp_right_rounded : Icons.navigation_rounded),
      9 => isLeft
          ? Icons.fork_left_rounded
          : (isRight ? Icons.fork_right_rounded : Icons.merge_rounded),
      10 => Icons.merge_rounded,
      11 || 12 || 13 => isRight
          ? Icons.roundabout_right_rounded
          : Icons.roundabout_left_rounded,
      14 => Icons.straight_rounded,
      19 => Icons.flag_rounded,
      _ => isLeft
          ? Icons.turn_left_rounded
          : (isRight ? Icons.turn_right_rounded : Icons.navigation_rounded),
    };
  }

  factory OpenHeadunitNavGuidance.fromChannelMap(Map<dynamic, dynamic> raw) {
    return OpenHeadunitNavGuidance(
      distanceMeters: (raw['distance_meters'] as num?)?.toInt() ?? -1,
      timeSeconds: (raw['time_seconds'] as num?)?.toInt() ?? -1,
      road: ((raw['road'] as String?) ?? '').trim(),
      currentRoad: ((raw['current_road'] as String?) ?? '').trim(),
      destination: ((raw['destination'] as String?) ?? '').trim(),
      nextEventType: (raw['next_event_type'] as num?)?.toInt() ?? 0,
      actionText: ((raw['action_text'] as String?) ?? '').trim(),
      turnSide: (raw['turn_side'] as num?)?.toInt() ?? 3,
      turnNumber: (raw['turn_number'] as num?)?.toInt() ?? -1,
      turnAngle: (raw['turn_angle'] as num?)?.toInt() ?? -1,
      totalDistanceMeters:
          (raw['total_distance_meters'] as num?)?.toInt() ?? -1,
      totalTimeSeconds: (raw['total_time_seconds'] as num?)?.toInt() ?? -1,
      estimatedArrival: ((raw['estimated_arrival'] as String?) ?? '').trim(),
      receivedAtMs: (raw['receivedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is OpenHeadunitNavGuidance &&
        other.distanceMeters == distanceMeters &&
        other.timeSeconds == timeSeconds &&
        other.road == road &&
        other.currentRoad == currentRoad &&
        other.destination == destination &&
        other.nextEventType == nextEventType &&
        other.actionText == actionText &&
        other.turnSide == turnSide &&
        other.turnNumber == turnNumber &&
        other.turnAngle == turnAngle &&
        other.totalDistanceMeters == totalDistanceMeters &&
        other.totalTimeSeconds == totalTimeSeconds &&
        other.estimatedArrival == estimatedArrival &&
        other.receivedAtMs == receivedAtMs;
  }

  @override
  int get hashCode => Object.hash(
        distanceMeters,
        timeSeconds,
        road,
        currentRoad,
        destination,
        nextEventType,
        actionText,
        turnSide,
        turnNumber,
        turnAngle,
        totalDistanceMeters,
        totalTimeSeconds,
        estimatedArrival,
        receivedAtMs,
      );
}

/// Estado de llamada telefónica entrante o activa detectado vía notificaciones del sistema.
@immutable
class OpenHeadunitCallState {
  final bool active;
  final bool ringing;
  final String caller;
  final String statusText;
  final String sourcePackage;
  final int receivedAtMs;

  const OpenHeadunitCallState({
    this.active = false,
    this.ringing = false,
    this.caller = '',
    this.statusText = '',
    this.sourcePackage = '',
    this.receivedAtMs = 0,
  });

  factory OpenHeadunitCallState.fromChannelMap(Map<dynamic, dynamic> raw) {
    return OpenHeadunitCallState(
      active: (raw['active'] as bool?) ?? false,
      ringing: (raw['ringing'] as bool?) ?? false,
      caller: ((raw['caller'] as String?) ?? '').trim(),
      statusText: ((raw['statusText'] as String?) ?? '').trim(),
      sourcePackage: ((raw['sourcePackage'] as String?) ?? '').trim(),
      receivedAtMs: (raw['receivedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is OpenHeadunitCallState &&
        other.active == active &&
        other.ringing == ringing &&
        other.caller == caller &&
        other.statusText == statusText &&
        other.sourcePackage == sourcePackage &&
        other.receivedAtMs == receivedAtMs;
  }

  @override
  int get hashCode => Object.hash(
        active,
        ringing,
        caller,
        statusText,
        sourcePackage,
        receivedAtMs,
      );
}

/// Estado agregado de integración con Open Headunit.
@immutable
class OpenHeadunitState {
  final bool isInstalled;
  final String? installedVersion;
  final bool zlinkDetected;
  final bool isLoading;
  final bool isSendingCommand;
  final String? lastFeedback;
  final OpenHeadunitSessionState session;
  final OpenHeadunitNavGuidance navigation;
  final bool navBannerDismissed;
  final OpenHeadunitCallState callState;
  final bool callBannerDismissed;

  const OpenHeadunitState({
    this.isInstalled = false,
    this.installedVersion,
    this.zlinkDetected = false,
    this.isLoading = false,
    this.isSendingCommand = false,
    this.lastFeedback,
    this.session = const OpenHeadunitSessionState(),
    this.navigation = const OpenHeadunitNavGuidance(),
    this.navBannerDismissed = false,
    this.callState = const OpenHeadunitCallState(),
    this.callBannerDismissed = false,
  });

  OpenHeadunitState copyWith({
    bool? isInstalled,
    String? installedVersion,
    bool clearVersion = false,
    bool? zlinkDetected,
    bool? isLoading,
    bool? isSendingCommand,
    String? lastFeedback,
    bool clearFeedback = false,
    OpenHeadunitSessionState? session,
    OpenHeadunitNavGuidance? navigation,
    bool? navBannerDismissed,
    OpenHeadunitCallState? callState,
    bool? callBannerDismissed,
  }) {
    return OpenHeadunitState(
      isInstalled: isInstalled ?? this.isInstalled,
      installedVersion:
          clearVersion ? null : (installedVersion ?? this.installedVersion),
      zlinkDetected: zlinkDetected ?? this.zlinkDetected,
      isLoading: isLoading ?? this.isLoading,
      isSendingCommand: isSendingCommand ?? this.isSendingCommand,
      lastFeedback: clearFeedback ? null : (lastFeedback ?? this.lastFeedback),
      session: session ?? this.session,
      navigation: navigation ?? this.navigation,
      navBannerDismissed: navBannerDismissed ?? this.navBannerDismissed,
      callState: callState ?? this.callState,
      callBannerDismissed: callBannerDismissed ?? this.callBannerDismissed,
    );
  }
}

/// Convierte el [ThemeMode] activo de la app al valor `day` / `night` / `auto` de Open Headunit.
String resolveOpenHeadunitNightMode(ThemeMode mode) => switch (mode) {
      ThemeMode.light => 'day',
      ThemeMode.dark => 'night',
      ThemeMode.system => 'auto',
    };

final RegExp _ipv4Pattern =
    RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');
final RegExp _macPattern = RegExp(r'^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$');

/// Clasifica un destino guardado/ingresado por el usuario en `ip`, `mac` o `device_name`.
Map<String, dynamic> classifyOpenHeadunitConnectTarget(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return <String, dynamic>{};

  final ipMatch = _ipv4Pattern.firstMatch(trimmed);
  if (ipMatch != null) {
    final validOctets = List<int>.generate(
      4,
      (i) => int.tryParse(ipMatch.group(i + 1) ?? '') ?? -1,
    ).every((n) => n >= 0 && n <= 255);
    if (validOctets) {
      return <String, dynamic>{'ip': trimmed};
    }
  }

  if (_macPattern.hasMatch(trimmed)) {
    return <String, dynamic>{'mac': trimmed.toUpperCase()};
  }

  return <String, dynamic>{'device_name': trimmed};
}
