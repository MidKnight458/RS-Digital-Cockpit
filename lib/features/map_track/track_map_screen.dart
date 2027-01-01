import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../android_auto/providers/open_headunit_provider.dart';
import '../cockpit_dashboard/widgets/launcher_dock_widget.dart';
import '../rs_monitor/services/tactile_sound_service.dart';
import '../settings/providers/app_settings_provider.dart';
import '../telemetry/providers/telemetry_providers.dart';
import '../telemetry/providers/vehicle_speed_provider.dart';
import 'map_providers.dart';

/// Vista **TRACK** (Mapa 2/3 con filtros simples + ruta azul calculada + Tarjeta Laps GPS 1/3)
/// y **Mini Google Maps** estilo videojuego en **COCKPIT** (`isMiniLiveMap: true`).
class TrackMapScreen extends ConsumerWidget {
  final bool isMiniLiveMap;

  const TrackMapScreen({
    super.key,
    this.isMiniLiveMap = false,
  });

  static const String _darkMapStyleJson = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#141820"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#9ca5b3"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#141820"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#28303d"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#ff6b00"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0b0e14"}]}
]
''';

  static String _formatClock(double seconds) {
    final totalTenths = (seconds * 10).round();
    final mins = totalTenths ~/ 600;
    final secs = (totalTenths % 600) ~/ 10;
    final tenths = totalTenths % 10;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}.$tenths';
  }

  static String _formatRouteSummary(
    TrackMapTelemetryState mapState,
    AppL10n l10n,
  ) {
    final distMeters = mapState.navigationDistanceMeters;
    if (distMeters == null) return '';
    final distStr = distMeters < 1000
        ? '${distMeters.round()} m'
        : '${(distMeters / 1000.0).toStringAsFixed(1)} km';
    if (mapState.isDirectFallbackRoute ||
        mapState.navigationDurationSec == null) {
      return '$distStr (${l10n.pick('línea directa', 'direct line')})';
    }
    final mins = (mapState.navigationDurationSec! / 60.0).round().clamp(1, 999);
    return '${l10n.pick('Ruta:', 'Route:')} $distStr • ~$mins min';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mapState = ref.watch(trackMapTelemetryProvider);
    final mapNotifier = ref.read(trackMapTelemetryProvider.notifier);
    final resolvedSpeed = ref.watch(resolvedVehicleSpeedProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final accentGold = RenaultSportPalette.accentGold(context);
    final insetBg = RenaultSportPalette.cardInsetBg(context);
    final insetBorder = RenaultSportPalette.cardInsetBorder(context);
    final subtleText = RenaultSportPalette.subtleText(context);
    final overlayBg = RenaultSportPalette.mapOverlayBg(context);
    final overlayFg = RenaultSportPalette.mapOverlayFg(context);
    final overlayBorder = RenaultSportPalette.mapOverlayBorder(context);
    final retro = RsRetroPalette.maybeOf(context);

    // =========================================================================
    // MODO 1: MINI GOOGLE MAPS EN COCKPIT (ESTILO VIDEOJUEGO CENTRADO)
    // =========================================================================
    if (isMiniLiveMap) {
      final miniMap2dLite = ref.watch(
        appSettingsProvider.select((s) => s.effectiveMiniMap2dLite),
      );
      return Card(
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            _ManagedMiniMapHost(
              initialPosition: mapState.currentGpsPosition,
              initialHeading: mapState.currentHeading,
              miniMap2dLite: miniMap2dLite,
              mapStyleJson: isDark ? _darkMapStyleJson : null,
              onMapCreated: mapNotifier.attachMiniMapController,
              onDisposeMap: mapNotifier.detachMiniMapController,
              markers: <Marker>{
                if (mapState.selectedPlace != null)
                  Marker(
                    markerId: MarkerId('mini_${mapState.selectedPlace!.id}'),
                    position: mapState.selectedPlace!.position,
                    icon: BitmapDescriptor.defaultMarkerWithHue(
                      BitmapDescriptor.hueBlue,
                    ),
                  ),
              },
              polylines: <Polyline>{
                if (mapState.navigationRoutePoints.length >= 2)
                  Polyline(
                    polylineId: const PolylineId('mini_poi_navigation_route'),
                    points: mapState.navigationRoutePoints,
                    color: const Color(0xFF1D8BFF),
                    width: 5,
                    jointType: JointType.round,
                    startCap: Cap.roundCap,
                    endCap: Cap.roundCap,
                    patterns: mapState.isDirectFallbackRoute
                        ? <PatternItem>[
                            PatternItem.dash(14),
                            PatternItem.gap(8),
                          ]
                        : const <PatternItem>[],
                  ),
              },
            ),

            // Bolita azul fija en el centro exacto de la tarjeta; el mapa gira y se mueve debajo
            IgnorePointer(
              child: Center(
                child: _CenteredVehicleBeacon(
                  hasFix: mapState.hasRealGpsFix,
                  isMoving: resolvedSpeed.hasSignal
                      ? resolvedSpeed.safeSpeedKmh >= 4.3
                      : mapState.currentSpeedMps >= 1.2,
                ),
              ),
            ),

            if (mapState.selectedPlace != null)
              Positioned(
                bottom: 8,
                left: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xE00F1115),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF1D8BFF).withValues(alpha: 0.75),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.directions_car_rounded,
                        size: 14,
                        color: Color(0xFF60A5FA),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          mapState.isCalculatingRoute
                              ? '${mapState.selectedPlace!.name} • ${l10n.pick('Calculando...', 'Calculating...')}'
                              : '${mapState.selectedPlace!.name} • ${_formatRouteSummary(mapState, l10n)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => mapNotifier.selectNearbyPlace(null),
                        borderRadius: BorderRadius.circular(6),
                        child: const Padding(
                          padding: EdgeInsets.all(2),
                          child: Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xDC0F1115),
                        borderRadius: BorderRadius.circular(8),
                        border:
                            Border.all(color: primary.withValues(alpha: 0.55)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.my_location_rounded,
                            size: 14,
                            color: primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              mapState.currentStreetName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Material(
                    color: const Color(0xDC0F1115),
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      onTap: () => ref
                          .read(cockpitTabProvider.notifier)
                          .selectTab(CockpitSectionTab.trackMapGps),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          Icons.open_in_full_rounded,
                          size: 14,
                          color: primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // =========================================================================
    // MODO 2: APARTADO TRACK (MAPA 2/3 CON FILTROS Y RUTA AZUL + LAPS 1/3)
    // =========================================================================
    final markers = <Marker>{
      if (mapState.startFinishPoint != null)
        Marker(
          markerId: const MarkerId('start_finish_flag'),
          position: mapState.startFinishPoint!,
          infoWindow: InfoWindow(
            title: l10n.pick('PUNTO DE PARTIDA / META', 'START / FINISH'),
            snippet: mapState.startStreetName,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
        ),
      ...mapState.nearbyPlaces.map(
        (place) {
          final isSelected = mapState.selectedPlace?.id == place.id;
          return Marker(
            markerId: MarkerId(place.id),
            position: place.position,
            infoWindow: InfoWindow(
              title: place.name,
              snippet: place.subtitle,
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              isSelected
                  ? BitmapDescriptor.hueBlue
                  : switch (place.filter) {
                      TrackMapFilter.workshops => BitmapDescriptor.hueOrange,
                      TrackMapFilter.gasStations => BitmapDescriptor.hueYellow,
                      TrackMapFilter.parking => BitmapDescriptor.hueAzure,
                    },
            ),
            onTap: () => mapNotifier.selectNearbyPlace(place),
          );
        },
      ),
    };

    final circles = <Circle>{
      if (mapState.startFinishPoint != null)
        Circle(
          circleId: const CircleId('start_finish_zone'),
          center: mapState.startFinishPoint!,
          radius: 25.0,
          fillColor: shiftGreen.withValues(alpha: 0.22),
          strokeColor: shiftGreen,
          strokeWidth: 2,
        ),
    };

    final polylines = <Polyline>{
      if (mapState.routePolylinePoints.length >= 2)
        Polyline(
          polylineId: const PolylineId('rs_real_lap_trace'),
          points: mapState.routePolylinePoints,
          color: primary,
          width: 5,
        ),
      if (mapState.navigationRoutePoints.length >= 2)
        Polyline(
          polylineId: const PolylineId('rs_poi_navigation_route'),
          points: mapState.navigationRoutePoints,
          color: const Color(0xFF1D8BFF),
          width: 6,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          patterns: mapState.isDirectFallbackRoute
              ? <PatternItem>[PatternItem.dash(18), PatternItem.gap(10)]
              : const <PatternItem>[],
        ),
    };

    final mapCard = Card(
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Listener(
            onPointerMove: (_) => mapNotifier.pauseTrackMapFollow(),
            child: _ManagedFullTrackMapHost(
              initialPosition: mapState.currentGpsPosition,
              mapStyleJson: isDark ? _darkMapStyleJson : null,
              onMapCreated: mapNotifier.attachFullTrackMapController,
              onDisposeMap: mapNotifier.detachFullTrackMapController,
              markers: markers,
              circles: circles,
              polylines: polylines,
              myLocationEnabled: mapState.hasRealGpsFix,
            ),
          ),

          // Barra superior de Filtros Simples (Talleres, Gasolineras, Estacionamientos)
          Positioned(
            top: 10,
            left: 10,
            right: 54,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ...TrackMapFilter.values.map((filter) {
                    final selected = mapState.activeFilter == filter;
                    final icon = switch (filter) {
                      TrackMapFilter.workshops => Icons.build_rounded,
                      TrackMapFilter.gasStations =>
                        Icons.local_gas_station_rounded,
                      TrackMapFilter.parking => Icons.local_parking_rounded,
                    };
                    final onPrimary = Theme.of(context).colorScheme.onPrimary;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        key: ValueKey<String>('track_filter_${filter.name}'),
                        showCheckmark: false,
                        avatar: Icon(
                          icon,
                          size: 16,
                          color: selected
                              ? onPrimary
                              : RenaultSportPalette.accentBlue(context),
                        ),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              filter.localizedLabel(l10n),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: selected ? onPrimary : overlayFg,
                              ),
                            ),
                            if (selected) ...[
                              const SizedBox(width: 5),
                              Icon(Icons.check_rounded,
                                  size: 14, color: onPrimary),
                            ],
                          ],
                        ),
                        selected: selected,
                        backgroundColor: overlayBg,
                        selectedColor: primary,
                        side: BorderSide(
                          color: selected ? primary : overlayBorder,
                        ),
                        onSelected: (_) => mapNotifier.toggleMapFilter(filter),
                      ),
                    );
                  }),
                  if (mapState.isLoadingPlaces)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: overlayBg,
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(20),
                        border: Border.all(color: overlayBorder),
                      ),
                      child: const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else if (mapState.activeFilter != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: overlayBg,
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(18),
                        border: Border.all(
                          color: shiftGreen.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Text(
                        l10n.pick(
                          '${mapState.nearbyPlaces.length} encontrados',
                          '${mapState.nearbyPlaces.length} found',
                        ),
                        style: AppTheme.telemetryNumericStyle(
                          fontSize: 10.5,
                          color: shiftGreen,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Botón Seguir / Re-centrar GPS en el conductor
          Positioned(
            top: 10,
            right: 10,
            child: Tooltip(
              message: mapState.followDriverOnTrackMap
                  ? l10n.pick('Siguiendo al conductor', 'Following driver')
                  : l10n.pick('Seguir al conductor', 'Follow driver'),
              child: Material(
                color: mapState.followDriverOnTrackMap
                    ? primary.withValues(alpha: 0.92)
                    : overlayBg,
                borderRadius: BorderRadius.circular(10),
                elevation: 2,
                child: InkWell(
                  onTap: mapNotifier.centerCameraOnCurrentLocation,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Icon(
                      mapState.followDriverOnTrackMap
                          ? Icons.gps_fixed_rounded
                          : Icons.gps_not_fixed_rounded,
                      size: 20,
                      color: mapState.followDriverOnTrackMap
                          ? Theme.of(context).colorScheme.onPrimary
                          : primary,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Tarjeta inferior al tocar un lugar filtrado: muestra distancia, tiempo y ruta azul
          if (mapState.selectedPlace != null)
            Positioned(
              bottom: 12,
              left: 12,
              right: 58,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xEB141820),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1D8BFF)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.place_rounded,
                      color: Color(0xFF1D8BFF),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            mapState.selectedPlace!.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            mapState.selectedPlace!.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 3),
                          if (mapState.isCalculatingRoute)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 11,
                                  height: 11,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: Color(0xFF60A5FA),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  l10n.pick(
                                    'Calculando ruta...',
                                    'Calculating route...',
                                  ),
                                  style: const TextStyle(
                                    color: Color(0xFF60A5FA),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            )
                          else if (mapState.navigationDistanceMeters != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.directions_car_rounded,
                                  size: 13,
                                  color: Color(0xFF60A5FA),
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    _formatRouteSummary(mapState, l10n),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.telemetryNumericStyle(
                                      fontSize: 11,
                                      color: const Color(0xFF60A5FA),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const ValueKey<String>(
                        'track_send_destination_button',
                      ),
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.pick(
                        'Navegar en Android Auto / GPS externo',
                        'Navigate in Android Auto / external GPS',
                      ),
                      onPressed: () {
                        TactileSoundHook.playTap();
                        final place = mapState.selectedPlace!;
                        ref
                            .read(openHeadunitProvider.notifier)
                            .navigateToDestination(
                              lat: place.position.latitude,
                              lng: place.position.longitude,
                              label: place.name,
                            );
                      },
                      icon: const Icon(
                        Icons.near_me_rounded,
                        color: Color(0xFF60A5FA),
                        size: 19,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.pick(
                        'Recalcular ruta desde posición actual',
                        'Recalculate route from current position',
                      ),
                      onPressed: mapState.isCalculatingRoute
                          ? null
                          : mapNotifier.recalculateRouteToSelectedPlace,
                      icon: const Icon(
                        Icons.alt_route_rounded,
                        color: Color(0xFF60A5FA),
                        size: 19,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: l10n.pick('Cerrar ruta', 'Close route'),
                      onPressed: () => mapNotifier.selectNearbyPlace(null),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    final Widget lapsCard = Card(
      child: LayoutBuilder(
        builder: (context, cardConstraints) {
          final isCompactVertical = cardConstraints.maxHeight < 340;
          final headerRow = Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  l10n.pick('CRONÓMETRO LAPS', 'LAP TIMER'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: isCompactVertical ? 14 : 15,
                    color: primary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: (mapState.isLapSessionActive ? shiftGreen : subtleText)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  mapState.isLapSessionActive
                      ? l10n.pick('ACTIVO', 'ACTIVE')
                      : l10n.pick('EN ESPERA', 'STANDBY'),
                  style: AppTheme.telemetryNumericStyle(
                    fontSize: 10,
                    color:
                        mapState.isLapSessionActive ? shiftGreen : subtleText,
                  ),
                ),
              ),
            ],
          );

          final actionButtons = Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: isCompactVertical
                      ? ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        )
                      : null,
                  onPressed: mapNotifier.setStartFinishPointAtCurrentLocation,
                  icon: const Icon(Icons.flag_rounded, size: 17),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      mapState.isLapSessionActive
                          ? l10n.pick(
                              'NUEVO PUNTO PARTIDA',
                              'NEW START POINT',
                            )
                          : l10n.pick(
                              'ESTABLECER PUNTO PARTIDA',
                              'SET START POINT',
                            ),
                    ),
                  ),
                ),
              ),
              if (mapState.isLapSessionActive) ...[
                const SizedBox(width: 6),
                IconButton.outlined(
                  tooltip: l10n.pick(
                    'Detener sesión de vueltas',
                    'Stop lap session',
                  ),
                  onPressed: mapNotifier.stopLapSession,
                  icon: const Icon(Icons.stop_rounded, size: 20),
                ),
              ],
            ],
          );

          final clockBox = Container(
            padding: EdgeInsets.all(isCompactVertical ? 10 : 12),
            decoration: BoxDecoration(
              color: insetBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: mapState.isLapSessionActive
                    ? shiftGreen.withValues(alpha: 0.5)
                    : insetBorder,
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.signpost_rounded,
                      size: 14,
                      color: accentGold,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        mapState.startStreetName.isNotEmpty
                            ? mapState.startStreetName
                            : mapState.currentStreetName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: accentGold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _formatClock(mapState.currentLapElapsedSec),
                    style: AppTheme.digitalDisplayStyle(
                      fontSize: isCompactVertical ? 28 : 34,
                      color: mapState.isLapSessionActive
                          ? shiftGreen
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  !mapState.isLapSessionActive
                      ? l10n.pick(
                          'Fija el punto de partida para cronometrar automáticamente',
                          'Set a start point to time laps automatically',
                        )
                      : (!mapState.hasLeftStartZone
                          ? l10n.pick(
                              'Aléjate >35m del punto (${mapState.distanceToStartMeters.round()}m)',
                              'Move >35m away from start (${mapState.distanceToStartMeters.round()}m)',
                            )
                          : l10n.pick(
                              'En vuelta • Al volver al punto (<25m) se registra la Lap',
                              'On lap • Crossing start (<25m) logs the lap',
                            )),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 10.5),
                ),
              ],
            ),
          );

          final lapsSummaryHeader = Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.pick(
                  'VUELTAS (${mapState.completedLaps.length})',
                  'LAPS (${mapState.completedLaps.length})',
                ),
                style: AppTheme.telemetryNumericStyle(
                  fontSize: 11.5,
                  color: primary,
                ),
              ),
              if (mapState.bestLapSec != null)
                Text(
                  l10n.pick(
                    'MEJOR: ${_formatClock(mapState.bestLapSec!)}',
                    'BEST: ${_formatClock(mapState.bestLapSec!)}',
                  ),
                  style: AppTheme.telemetryNumericStyle(
                    fontSize: 11,
                    color: shiftGreen,
                  ),
                ),
            ],
          );

          Widget buildLapTile(TrackLapEntry lap) {
            final isBest = mapState.bestLapSec != null &&
                (lap.durationSec - mapState.bestLapSec!).abs() < 0.05;
            return Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: isBest ? shiftGreen.withValues(alpha: 0.14) : insetBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isBest ? shiftGreen : insetBorder,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'LAP ${lap.lapNumber}',
                    style: AppTheme.renaultSportHeaderStyle(
                      fontSize: 13,
                      color: isBest ? shiftGreen : primary,
                    ),
                  ),
                  Text(
                    lap.formattedTime,
                    style: AppTheme.telemetryNumericStyle(
                      fontSize: 14,
                      color: isBest
                          ? shiftGreen
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            );
          }

          if (isCompactVertical) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  headerRow,
                  const SizedBox(height: 6),
                  actionButtons,
                  const SizedBox(height: 8),
                  clockBox,
                  if (mapState.firebaseSyncStatus != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.cloud_done_rounded,
                          size: 14,
                          color: shiftGreen,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            mapState.firebaseSyncStatus!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: shiftGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const Divider(height: 12),
                  lapsSummaryHeader,
                  const SizedBox(height: 6),
                  if (mapState.completedLaps.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        l10n.pick(
                          'Aún no se han completado vueltas.\nAl pasar nuevamente por el punto de partida se sumará la Lap y se subirá a Firebase.',
                          'No laps completed yet.\nCrossing the start/finish point again will record the lap and sync to Firebase.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: subtleText,
                        ),
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: mapState.completedLaps.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, idx) =>
                          buildLapTile(mapState.completedLaps[idx]),
                    ),
                ],
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                headerRow,
                const SizedBox(height: 8),
                actionButtons,
                const SizedBox(height: 10),
                clockBox,
                if (mapState.firebaseSyncStatus != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.cloud_done_rounded,
                        size: 14,
                        color: shiftGreen,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          mapState.firebaseSyncStatus!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: shiftGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const Divider(height: 16),
                lapsSummaryHeader,
                const SizedBox(height: 6),
                Expanded(
                  child: mapState.completedLaps.isEmpty
                      ? Center(
                          child: Text(
                            l10n.pick(
                              'Aún no se han completado vueltas.\nAl pasar nuevamente por el punto de partida se sumará la Lap y se subirá a Firebase.',
                              'No laps completed yet.\nCrossing the start/finish point again will record the lap and sync to Firebase.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: subtleText,
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: mapState.completedLaps.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (_, idx) =>
                              buildLapTile(mapState.completedLaps[idx]),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );

    final telemetrySidePanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: lapsCard),
        const SizedBox(height: 8),
        const _ZeroToHundredSprintCard(),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 740;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 1, child: telemetrySidePanel),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: mapCard),
            ],
          );
        }

        return Column(
          children: [
            Expanded(flex: 48, child: telemetrySidePanel),
            const SizedBox(height: 10),
            Expanded(flex: 52, child: mapCard),
          ],
        );
      },
    );
  }
}

class _ZeroToHundredSprintCard extends ConsumerWidget {
  const _ZeroToHundredSprintCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sprint = ref.watch(zeroToHundredSprintProvider);
    final notifier = ref.read(zeroToHundredSprintProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final accentGold = RenaultSportPalette.accentGold(context);
    final cyan = RenaultSportPalette.accentCyan(context);
    final subtleText = RenaultSportPalette.subtleText(context);

    final (statusLabel, statusColor) = switch (sprint.phase) {
      ZeroToHundredPhase.waitingForStop => (
          l10n.pick('DETÉN EL AUTO', 'STOP TO ARM'),
          subtleText,
        ),
      ZeroToHundredPhase.armedReady => (
          l10n.pick('LISTO (ARME)', 'ARMED READY'),
          accentGold,
        ),
      ZeroToHundredPhase.running => (
          l10n.pick('CORRIENDO...', 'TIMING...'),
          shiftGreen,
        ),
      ZeroToHundredPhase.completed => (
          l10n.pick('COMPLETADO', 'COMPLETED'),
          cyan,
        ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.bolt_rounded, size: 16, color: accentGold),
                const SizedBox(width: 5),
                Text(
                  '0-100 KM/H',
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 13,
                    color: primary,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      statusLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 9.5,
                        color: statusColor,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: notifier.resetSprint,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.refresh_rounded,
                      size: 16,
                      color: subtleText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        Text(
                          '${sprint.elapsedSec.toStringAsFixed(2)}s',
                          style: AppTheme.digitalDisplayStyle(
                            fontSize: 22,
                            color: sprint.phase == ZeroToHundredPhase.running
                                ? shiftGreen
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: RenaultSportPalette.cardInsetBg(context),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color:
                                  RenaultSportPalette.cardInsetBorder(context),
                            ),
                          ),
                          child: Text(
                            '${sprint.liveSpeedKmh.round()} km/h',
                            style: AppTheme.telemetryNumericStyle(
                              fontSize: 11.5,
                              color: primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${l10n.pick('MEJOR', 'BEST')}: '
                      '${sprint.bestZeroToHundredSec != null ? '${sprint.bestZeroToHundredSec!.toStringAsFixed(2)}s' : '--'}',
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 10.5,
                        color: shiftGreen,
                      ),
                    ),
                    Text(
                      '0-60: ${sprint.zeroToSixtySec != null ? '${sprint.zeroToSixtySec!.toStringAsFixed(2)}s' : '--'}'
                      '${sprint.lastCompletedSec != null ? ' • ${l10n.pick('ÚLT', 'LAST')}: ${sprint.lastCompletedSec!.toStringAsFixed(2)}s' : ''}',
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 9.5,
                        color: subtleText,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CenteredVehicleBeacon extends StatelessWidget {
  final bool hasFix;
  final bool isMoving;

  const _CenteredVehicleBeacon({
    required this.hasFix,
    required this.isMoving,
  });

  @override
  Widget build(BuildContext context) {
    final beaconColor = hasFix
        ? const Color(0xFF2563EB)
        : Theme.of(context).colorScheme.primary;

    return SizedBox(
      width: 46,
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: beaconColor.withValues(alpha: 0.24),
            ),
          ),
          if (isMoving)
            Positioned(
              top: 0,
              child: Icon(
                Icons.arrow_drop_up_rounded,
                size: 20,
                color: beaconColor,
              ),
            ),
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 6,
                ),
              ],
            ),
            child: Center(
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: beaconColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ManagedMiniMapHost extends StatefulWidget {
  final LatLng initialPosition;
  final double initialHeading;
  final bool miniMap2dLite;
  final String? mapStyleJson;
  final void Function(GoogleMapController controller) onMapCreated;
  final VoidCallback onDisposeMap;
  final Set<Marker> markers;
  final Set<Polyline> polylines;

  const _ManagedMiniMapHost({
    required this.initialPosition,
    required this.initialHeading,
    required this.miniMap2dLite,
    required this.mapStyleJson,
    required this.onMapCreated,
    required this.onDisposeMap,
    required this.markers,
    required this.polylines,
  });

  @override
  State<_ManagedMiniMapHost> createState() => _ManagedMiniMapHostState();
}

class _ManagedMiniMapHostState extends State<_ManagedMiniMapHost> {
  @override
  void dispose() {
    widget.onDisposeMap();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: widget.initialPosition,
        zoom: 17.2,
        bearing: widget.initialHeading,
        tilt: widget.miniMap2dLite ? 0.0 : 35.0,
      ),
      style: widget.mapStyleJson,
      onMapCreated: widget.onMapCreated,
      markers: widget.markers,
      polylines: widget.polylines,
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      scrollGesturesEnabled: false,
      zoomGesturesEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      compassEnabled: false,
      mapToolbarEnabled: false,
      buildingsEnabled: !widget.miniMap2dLite,
    );
  }
}

class _ManagedFullTrackMapHost extends StatefulWidget {
  final LatLng initialPosition;
  final String? mapStyleJson;
  final void Function(GoogleMapController controller) onMapCreated;
  final VoidCallback onDisposeMap;
  final Set<Marker> markers;
  final Set<Circle> circles;
  final Set<Polyline> polylines;
  final bool myLocationEnabled;

  const _ManagedFullTrackMapHost({
    required this.initialPosition,
    required this.mapStyleJson,
    required this.onMapCreated,
    required this.onDisposeMap,
    required this.markers,
    required this.circles,
    required this.polylines,
    required this.myLocationEnabled,
  });

  @override
  State<_ManagedFullTrackMapHost> createState() =>
      _ManagedFullTrackMapHostState();
}

class _ManagedFullTrackMapHostState extends State<_ManagedFullTrackMapHost> {
  @override
  void dispose() {
    widget.onDisposeMap();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: widget.initialPosition,
        zoom: 16.2,
      ),
      style: widget.mapStyleJson,
      onMapCreated: widget.onMapCreated,
      markers: widget.markers,
      circles: widget.circles,
      polylines: widget.polylines,
      myLocationEnabled: widget.myLocationEnabled,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: true,
      compassEnabled: true,
      mapToolbarEnabled: false,
    );
  }
}
