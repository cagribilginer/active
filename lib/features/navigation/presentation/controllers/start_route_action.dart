import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/companion/presentation/controllers/location_provider.dart';
import 'package:active/features/navigation/data/services/routing_service.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';

/// Shared "start navigation" action used by UI surfaces that want to kick off
/// a walking route to a POI (e.g. the Go button in the Nearby Places sheet).
///
/// Reads the user's current location from [locationNotifierProvider], asks the
/// registered [RoutingService] for a route, and publishes the result into
/// [activeRouteProvider]. Progress is reported via [routeRequestStatusProvider]
/// so callers don't need to await this future.
Future<void> startRouteToPoi(WidgetRef ref, ArPoi poi) async {
  final statusCtl = ref.read(routeRequestStatusProvider.notifier);
  final routeNotifier = ref.read(activeRouteProvider.notifier);
  final locationState = ref.read(locationNotifierProvider);

  final origin = locationState.valueOrNull;
  if (origin == null) {
    statusCtl.state = RouteRequestStatus.failed;
    return;
  }

  statusCtl.state = RouteRequestStatus.loading;
  try {
    final result = await getIt<RoutingService>().getRoute(
      originLat: origin.latitude,
      originLng: origin.longitude,
      destLat: poi.lat,
      destLng: poi.lng,
    );
    routeNotifier.set(result);
    statusCtl.state = RouteRequestStatus.idle;
  } catch (_) {
    statusCtl.state = RouteRequestStatus.failed;
  }
}
