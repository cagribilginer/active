import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/companion/presentation/controllers/location_provider.dart';
import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:active/features/navigation/data/services/routing_service.dart';
import 'package:active/features/navigation/data/services/safe_routing_service.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';

/// Shared "start navigation" action used by UI surfaces that want to kick off
/// a walking route to a POI (e.g. the Go button in the Nearby Places sheet).
///
/// Reads the user's current location from [locationNotifierProvider], asks the
/// registered [RoutingService] for a route, and publishes the result into
/// [activeRouteProvider]. Progress is reported via [routeRequestStatusProvider]
/// so callers don't need to await this future.
///
/// After a successful route fetch, registers the polyline with [ArSessionService]
/// so off-route rerouting is monitored automatically.
Future<void> startRouteToPoi(WidgetRef ref, ArPoi poi) async {
  final statusCtl = ref.read(routeRequestStatusProvider.notifier);
  final routeNotifier = ref.read(activeRouteProvider.notifier);

  statusCtl.state = RouteRequestStatus.loading;
  try {
    // Capture notifier synchronously — ref must not be accessed after any await
    // because the widget (NearbyPlacesSheet) is popped before this function runs
    // and the WidgetRef becomes invalid mid-async.
    final locationNotifier = ref.read(locationNotifierProvider.notifier);
    if (ref.read(locationNotifierProvider).valueOrNull == null) {
      await locationNotifier.fetch();
    }

    final origin = locationNotifier.currentLocation;
    if (origin == null) {
      statusCtl.state = RouteRequestStatus.failed;
      return;
    }

    // Capture safety preference before any await — ref becomes invalid after pop.
    final useSafeRouting = ref.read(safetyRoutingProvider);

    Future<RouteResult> fetchRoute(double oLat, double oLng) =>
        useSafeRouting
            ? getIt<SafeRoutingService>().getRoute(
                originLat: oLat,
                originLng: oLng,
                destLat: poi.lat,
                destLng: poi.lng,
              )
            : getIt<RoutingService>().getRoute(
                originLat: oLat,
                originLng: oLng,
                destLat: poi.lat,
                destLng: poi.lng,
              );

    final result = await fetchRoute(origin.latitude, origin.longitude);
    // Only publish when polyline geometry is present — prevents 'first-go-no-map'.
    if (result.polylinePoints.isEmpty) {
      statusCtl.state = RouteRequestStatus.failed;
      return;
    }
    routeNotifier.set(result);
    statusCtl.state = RouteRequestStatus.idle;

    // Register the polyline with ArSessionService for off-route monitoring.
    // The reroute callback re-runs the same fetch from the new position.
    final arService = GetIt.instance<ArSessionService>();
    final flatPoints = <double>[];
    for (final p in result.polylinePoints) {
      flatPoints.add(p.latitude);
      flatPoints.add(p.longitude);
    }
    arService.setActiveRoute(
      polylineLatLngs: flatPoints,
      onRerouteRequested: (double rerouteLat, double rerouteLng) async {
        try {
          final rerouted = await fetchRoute(rerouteLat, rerouteLng);
          if (rerouted.polylinePoints.isEmpty) return;
          routeNotifier.set(rerouted);
          // Update the registered polyline so the next check uses the new path.
          final newFlat = <double>[];
          for (final p in rerouted.polylinePoints) {
            newFlat.add(p.latitude);
            newFlat.add(p.longitude);
          }
          arService.setActiveRoute(
            polylineLatLngs: newFlat,
            onRerouteRequested: (lat, lng) {}, // replaced on next startRouteToPoi
          );
        } catch (_) {
          // Non-fatal: reroute failure leaves the old route visible.
        }
      },
    );
  } catch (_) {
    statusCtl.state = RouteRequestStatus.failed;
  }
}
