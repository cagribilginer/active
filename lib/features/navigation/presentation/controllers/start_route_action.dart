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
/// so callers don't need to await this future. When safety routing is enabled,
/// [isCalculatingSafetyRouteProvider] is true for the same interval so the
/// AR mini-map can show a loading state.
///
/// After a successful route fetch, registers the polyline with [ArSessionService]
/// so off-route rerouting is monitored automatically.
Future<void> startRouteToPoi(WidgetRef ref, ArPoi poi) async {
  final statusCtl = ref.read(routeRequestStatusProvider.notifier);
  final routeNotifier = ref.read(activeRouteProvider.notifier);
  final calculatingSafetyCtl =
      ref.read(isCalculatingSafetyRouteProvider.notifier);
  // Read before any await so the mini-map can hide stale geometry immediately.
  final useSafeRouting = ref.read(safetyRoutingProvider);

  statusCtl.state = RouteRequestStatus.loading;
  if (useSafeRouting) {
    calculatingSafetyCtl.state = true;
  }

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

    final fetched = await fetchRoute(origin.latitude, origin.longitude);
    // Only publish when polyline geometry is present — prevents 'first-go-no-map'.
    if (fetched.polylinePoints.isEmpty) {
      statusCtl.state = RouteRequestStatus.failed;
      return;
    }
    // Always tag the route with the POI name so the mini-map ETA overlay can
    // show the destination label, regardless of routing backend.
    final result = fetched.destinationName == null || fetched.destinationName!.isEmpty
        ? fetched.copyWith(destinationName: poi.name)
        : fetched;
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
        if (useSafeRouting) {
          calculatingSafetyCtl.state = true;
        }
        try {
          final reroutedRaw = await fetchRoute(rerouteLat, rerouteLng);
          if (reroutedRaw.polylinePoints.isEmpty) return;
          final rerouted = reroutedRaw.destinationName == null ||
                  reroutedRaw.destinationName!.isEmpty
              ? reroutedRaw.copyWith(destinationName: poi.name)
              : reroutedRaw;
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
        } finally {
          if (useSafeRouting) {
            calculatingSafetyCtl.state = false;
          }
        }
      },
    );
  } catch (_) {
    statusCtl.state = RouteRequestStatus.failed;
  } finally {
    if (useSafeRouting) {
      calculatingSafetyCtl.state = false;
    }
  }
}
