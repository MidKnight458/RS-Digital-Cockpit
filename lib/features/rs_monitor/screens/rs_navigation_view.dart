import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../map_track/map_providers.dart';
import '../providers/rs_readout_slots_provider.dart';
import '../services/tactile_sound_service.dart';
import '../widgets/rs_retro_widgets.dart';

/// Vista **NAVEGACIÓN** en estilo R.S. Monitor / Renault LCD:
/// Mapa interactivo Google Maps a la izquierda (3fr) + 3 paneles verticales hold-3s a la derecha (1fr).
class RsNavigationView extends ConsumerWidget {
  const RsNavigationView({super.key});

  static const String _darkRetroMapStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#090604"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#ff651a"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#090604"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#24150a"}]},
  {"featureType":"road.arterial","elementType":"geometry.stroke","stylers":[{"color":"#a53e12"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#3b200c"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#040302"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]}
]
''';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context) ?? RsRetroPalette.rsMonitor;
    final mapState = ref.watch(trackMapTelemetryProvider);
    final mapNotifier = ref.read(trackMapTelemetryProvider.notifier);

    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('rs_nav_driver'),
        position: mapState.currentGpsPosition,
        rotation: mapState.currentHeading,
        flat: true,
        anchor: const Offset(0.5, 0.5),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
      ),
      if (mapState.startFinishPoint != null)
        Marker(
          markerId: const MarkerId('rs_nav_start'),
          position: mapState.startFinishPoint!,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueYellow,
          ),
        ),
      ...mapState.nearbyPlaces.map(
        (place) => Marker(
          markerId: MarkerId(place.id),
          position: place.position,
          infoWindow: InfoWindow(title: place.name, snippet: place.subtitle),
          onTap: () => mapNotifier.selectNearbyPlace(place),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            place == mapState.selectedPlace
                ? BitmapDescriptor.hueAzure
                : BitmapDescriptor.hueRed,
          ),
        ),
      ),
    };

    final polylines = <Polyline>{
      if (mapState.routePolylinePoints.length >= 2)
        Polyline(
          polylineId: const PolylineId('rs_nav_trace'),
          points: mapState.routePolylinePoints,
          color: retro.ink,
          width: 4,
        ),
      if (mapState.navigationRoutePoints.length >= 2)
        Polyline(
          polylineId: const PolylineId('rs_nav_poi_route'),
          points: mapState.navigationRoutePoints,
          color: const Color(0xFFFFD100),
          width: 5,
        ),
    };

    final mapViewport = Container(
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border.all(
          color:
              retro.style == CockpitUiStyle.rsMonitor ? retro.ink : retro.line,
          width: 1.5,
        ),
      ),
      child: Stack(
        children: [
          Listener(
            onPointerMove: (_) => mapNotifier.pauseTrackMapFollow(),
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: mapState.currentGpsPosition,
                zoom: 16.0,
                bearing: mapState.currentHeading,
              ),
              onMapCreated: mapNotifier.attachFullTrackMapController,
              style: retro.style == CockpitUiStyle.rsMonitor
                  ? _darkRetroMapStyle
                  : null,
              myLocationEnabled: false,
              myLocationButtonEnabled: false,
              compassEnabled: false,
              mapToolbarEnabled: false,
              zoomControlsEnabled: false,
              markers: markers,
              polylines: polylines,
            ),
          ),
          // Barra superior POI + Seguimiento GPS en estética retro
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: TrackMapFilter.values.map((f) {
                        final selected = mapState.activeFilter == f;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: RsActionButton(
                            label: f.localizedLabel(l10n),
                            active: selected,
                            fontSize: 12.5,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            onPressed: () => mapNotifier.toggleMapFilter(f),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () {
                    ref.read(tactileSoundProvider.notifier).playTap();
                    mapNotifier.centerCameraOnCurrentLocation();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: mapState.followDriverOnTrackMap
                          ? retro.inverseBg
                          : retro.bg.withValues(alpha: 0.92),
                      border: Border.all(color: retro.ink, width: 1.8),
                    ),
                    child: Icon(
                      mapState.followDriverOnTrackMap
                          ? Icons.gps_fixed_rounded
                          : Icons.gps_not_fixed_rounded,
                      size: 18,
                      color: mapState.followDriverOnTrackMap
                          ? retro.inverseFg
                          : retro.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 8,
            bottom: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: retro.bg.withValues(alpha: 0.9),
                border: Border.all(color: retro.line, width: 1.2),
              ),
              child: Text(
                mapState.selectedPlace != null
                    ? '${mapState.selectedPlace!.name} (${mapState.navigationDistanceMeters != null ? '${(mapState.navigationDistanceMeters! / 1000.0).toStringAsFixed(1)} km' : '--'})'
                    : '${mapState.currentStreetName} · ${mapState.hasRealGpsFix ? 'GPS OK' : l10n.pick('BUSCANDO GPS', 'SEARCHING GPS')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.rsMatrixStyle(fontSize: 13, color: retro.ink),
              ),
            ),
          ),
        ],
      ),
    );

    final rightReadings = [
      _navSlot('nav_0', RsMetricId.speedKmh, l10n),
      _navSlot('nav_1', RsMetricId.rpm, l10n),
      _navSlot('nav_2', RsMetricId.horizontalG, l10n),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.pick(
            'MAPA GPS EN VIVO + TELEMETRÍA · MANTÉN UNA LECTURA 3 S PARA CAMBIAR',
            'LIVE GPS MAP WITH VEHICLE DATA · HOLD A READING 3 S TO CHANGE',
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.rsMatrixStyle(fontSize: 13.5, color: retro.muted),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 680) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: mapViewport),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 1,
                      child: Column(
                        children: [
                          Expanded(child: rightReadings[0]),
                          const SizedBox(height: 8),
                          Expanded(child: rightReadings[1]),
                          const SizedBox(height: 8),
                          Expanded(child: rightReadings[2]),
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                children: [
                  Expanded(flex: 65, child: mapViewport),
                  const SizedBox(height: 8),
                  Expanded(
                    flex: 35,
                    child: Row(
                      children: [
                        Expanded(child: rightReadings[0]),
                        const SizedBox(width: 8),
                        Expanded(child: rightReadings[1]),
                        const SizedBox(width: 8),
                        Expanded(child: rightReadings[2]),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _navSlot(String slotId, RsMetricId defaultMetric, AppL10n l10n) {
    return RsHoldableReadingCard(
      slotId: slotId,
      defaultMetric: defaultMetric,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      builder: (_, r, metric, eval) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              metric.localizedLabel(l10n).toUpperCase(),
              style: AppTheme.rsMatrixStyle(fontSize: 16, color: r.ink),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  eval.valueText,
                  style: rsReadingTextStyle(r, fontSize: 42),
                ),
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              eval.unitText,
              style: AppTheme.rsMatrixStyle(fontSize: 14, color: r.ink),
            ),
          ),
        ],
      ),
    );
  }
}
