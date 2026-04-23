import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:active/core/theme/app_colors.dart';
import 'package:active/features/navigation/data/models/poi_data_model.dart';
import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:active/features/navigation/data/services/routing_service.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';

/// Shared map-routing state and methods for screens that display a Google Map
/// with Istanbul POI markers and in-app route calculation.
///
/// Host State classes must implement [userLocation], [mapController], and
/// [pois]. The mixin owns [activeRoute], [routeLoading], [routeError], and
/// [selectedPoiIndex].
mixin MapRoutingMixin<T extends StatefulWidget> on State<T> {
  // ── Abstract getters — must be implemented by the host State ───────────────

  LatLng? get userLocation;
  Completer<GoogleMapController> get mapController;
  List<PoiModel> get pois;

  // ── Mixin-owned state ──────────────────────────────────────────────────────

  RouteResult? activeRoute;
  bool routeLoading = false;
  String? routeError;
  int selectedPoiIndex = -1;

  // ── POI selection ──────────────────────────────────────────────────────────

  Future<void> selectPoi(int index) async {
    setState(() {
      selectedPoiIndex = selectedPoiIndex == index ? -1 : index;
      activeRoute = null;
      routeError = null;
    });
    _readActiveRouteNotifier()?.clear();

    if (selectedPoiIndex == -1) return;

    final poi = pois[selectedPoiIndex];
    final target = LatLng(poi.lat, poi.lng);

    if (mapController.isCompleted) {
      final c = await mapController.future;
      await c.animateCamera(CameraUpdate.newLatLngZoom(target, 15.5));
    }
  }

  // ── Routing ────────────────────────────────────────────────────────────────

  Future<void> requestRoute() async {
    if (selectedPoiIndex == -1) return;

    if (userLocation == null) {
      setState(() => routeError = 'Location unavailable.');
      return;
    }

    setState(() {
      routeLoading = true;
      routeError = null;
      activeRoute = null;
    });

    try {
      final routingService = GetIt.instance<RoutingService>();
      final poi = pois[selectedPoiIndex];

      final result = await routingService.getRoute(
        originLat: userLocation!.latitude,
        originLng: userLocation!.longitude,
        destLat: poi.lat,
        destLng: poi.lng,
      );

      if (!mounted) return;
      setState(() {
        activeRoute = result;
        routeLoading = false;
      });
      _readActiveRouteNotifier()?.set(result);
      await fitRouteBounds();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        routeError = 'Could not load route: $e';
        routeLoading = false;
      });
    }
  }

  Future<void> fitRouteBounds() async {
    if (activeRoute == null || userLocation == null) return;
    if (selectedPoiIndex == -1) return;
    if (!mapController.isCompleted) return;

    final poi = pois[selectedPoiIndex];
    final dest = LatLng(poi.lat, poi.lng);

    double south = userLocation!.latitude;
    double north = userLocation!.latitude;
    double west = userLocation!.longitude;
    double east = userLocation!.longitude;

    for (final p in [dest, ...activeRoute!.polylinePoints]) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );

    final c = await mapController.future;
    await c.animateCamera(CameraUpdate.newLatLngBounds(bounds, 60));
  }

  void clearRoute() {
    setState(() {
      activeRoute = null;
      routeError = null;
    });
    _readActiveRouteNotifier()?.clear();
  }

  /// Returns the [ActiveRouteNotifier] from the ambient [ProviderScope] so
  /// non-Consumer hosts can still publish route updates. Returns null if no
  /// scope is mounted (e.g., during dispose); callers should no-op in that case.
  ActiveRouteNotifier? _readActiveRouteNotifier() {
    if (!mounted) return null;
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(activeRouteProvider.notifier);
  }

  // ── Map overlay builders ───────────────────────────────────────────────────

  /// Builds the full set of POI markers plus the optional user-location marker.
  ///
  /// [onTap] receives the POI index and must return the tap callback for that
  /// marker. [userLocationParam] is passed explicitly so callers can supply
  /// the host-state value without relying on the abstract getter indirection.
  Set<Marker> buildMarkers(
    VoidCallback Function(int) onTap,
    LatLng? userLocationParam,
  ) {
    final markers = pois.asMap().entries.map((e) {
      final i = e.key;
      final poi = e.value;
      return Marker(
        markerId: MarkerId(poi.id),
        position: LatLng(poi.lat, poi.lng),
        icon: selectedPoiIndex == i
            ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure)
            : BitmapDescriptor.defaultMarker,
        infoWindow: InfoWindow(
          title: poi.name,
          snippet: '${poi.distance} km away',
        ),
        onTap: onTap(i),
      );
    }).toSet();

    if (userLocationParam != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('user_location'),
          position: userLocationParam,
          icon: kIsWeb
              ? BitmapDescriptor.defaultMarker
              : BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueViolet,
                ),
          infoWindow: const InfoWindow(title: 'You are here'),
        ),
      );
    }

    return markers;
  }

  Set<Polyline> buildPolylines() {
    if (activeRoute == null) return {};
    return {
      Polyline(
        polylineId: const PolylineId('active_route'),
        points: activeRoute!.polylinePoints,
        color: AppColors.primary,
        width: 5,
      ),
    };
  }

  /// Extra visibility on web where the plugin does not render the blue dot.
  Set<Circle> buildUserCircles(LatLng? userLocationParam) {
    if (!kIsWeb || userLocationParam == null) return {};
    return {
      Circle(
        circleId: const CircleId('user_location_radius'),
        center: userLocationParam,
        radius: 55,
        fillColor: AppColors.primary.withValues(alpha: 0.22),
        strokeColor: AppColors.primary,
        strokeWidth: 2,
      ),
    };
  }
}
