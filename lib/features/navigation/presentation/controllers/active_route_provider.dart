import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/navigation/data/models/route_result.dart';

/// Shared holder for the route currently being navigated. Any screen can
/// read this to render the active polyline (Navigation page, AR mini-map).
class ActiveRouteNotifier extends StateNotifier<RouteResult?> {
  ActiveRouteNotifier(this._ref) : super(null);

  final Ref _ref;

  void set(RouteResult route) => state = route;

  void clear() {
    state = null;
    _ref.read(isCalculatingSafetyRouteProvider.notifier).state = false;
    _ref.read(routeRequestStatusProvider.notifier).state =
        RouteRequestStatus.idle;
  }
}

final activeRouteProvider =
    StateNotifierProvider<ActiveRouteNotifier, RouteResult?>(
      (ref) => ActiveRouteNotifier(ref),
    );

/// Tracks the in-flight state of a route request initiated by UI actions
/// (e.g. the "Go" button in the Nearby Places sheet). Separate from
/// [activeRouteProvider] so the committed route model stays a simple
/// `RouteResult?` — UIs that care about fetch progress watch this instead.
enum RouteRequestStatus { idle, loading, failed }

final routeRequestStatusProvider = StateProvider<RouteRequestStatus>(
  (ref) => RouteRequestStatus.idle,
);

/// True while a safety-scored route is being fetched (Nearby Places "Go",
/// chat deep-link, or off-route reroute). The AR mini-map uses this to hide
/// stale polylines and show a loading overlay until [activeRouteProvider] is
/// updated.
final isCalculatingSafetyRouteProvider = StateProvider<bool>((ref) => false);
