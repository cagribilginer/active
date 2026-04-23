import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/navigation/data/models/route_result.dart';

/// Shared holder for the route currently being navigated. Any screen can
/// read this to render the active polyline (Navigation page, AR mini-map).
class ActiveRouteNotifier extends StateNotifier<RouteResult?> {
  ActiveRouteNotifier() : super(null);

  void set(RouteResult route) => state = route;

  void clear() => state = null;
}

final activeRouteProvider =
    StateNotifierProvider<ActiveRouteNotifier, RouteResult?>(
      (ref) => ActiveRouteNotifier(),
    );
