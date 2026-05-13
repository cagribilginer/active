import 'package:flutter_test/flutter_test.dart';

import 'package:active/features/navigation/data/models/safe_navigate_response.dart';

/// Contract test for the `RouteIntent` decoder used by the safety-OFF
/// route-rendering path in `MainCompanionMessageController`.
///
/// The backend (`app/agent/nodes/companion.py`) writes this shape into
/// `route_intent` whenever `safety_routing == false` and the user asked for
/// directions. The Flutter client must decode every variant we emit so it
/// can hand the destination to `RoutingService` and publish the resulting
/// polyline into `activeRouteProvider` for `ARMinimap`.
void main() {
  group('RouteIntent.fromJson', () {
    test('decodes the full backend payload', () {
      final intent = RouteIntent.fromJson(<String, dynamic>{
        'destination_latitude': 41.0106,
        'destination_longitude': 28.9680,
        'origin_latitude': 41.0086,
        'origin_longitude': 28.9802,
        'destination_name': 'Grand Bazaar',
        'travel_mode': 'walk',
      });

      expect(intent.destinationLat, 41.0106);
      expect(intent.destinationLng, 28.9680);
      expect(intent.originLat, 41.0086);
      expect(intent.originLng, 28.9802);
      expect(intent.destinationName, 'Grand Bazaar');
      expect(intent.travelMode, 'walk');
    });

    test('falls back to defaults when optional fields are missing', () {
      final intent = RouteIntent.fromJson(<String, dynamic>{
        'destination_latitude': 41.05,
        'destination_longitude': 28.95,
      });

      expect(intent.destinationLat, 41.05);
      expect(intent.destinationLng, 28.95);
      expect(intent.originLat, isNull);
      expect(intent.originLng, isNull);
      expect(intent.destinationName, '');
      expect(intent.travelMode, 'walk');
    });

    test('handles integer numeric inputs without throwing', () {
      // The Routes/Companion path can serialise whole-number coords as int.
      final intent = RouteIntent.fromJson(<String, dynamic>{
        'destination_latitude': 41,
        'destination_longitude': 28,
        'origin_latitude': 40,
        'origin_longitude': 27,
      });

      expect(intent.destinationLat, 41.0);
      expect(intent.destinationLng, 28.0);
      expect(intent.originLat, 40.0);
      expect(intent.originLng, 27.0);
    });

    test('preserves a non-walk travel mode', () {
      final intent = RouteIntent.fromJson(<String, dynamic>{
        'destination_latitude': 41.0,
        'destination_longitude': 28.0,
        'travel_mode': 'transit',
      });

      expect(intent.travelMode, 'transit');
    });

    test('throws when destination coordinates are missing', () {
      // The controller treats a thrown decoder as "no usable route_intent" —
      // but it must still be a clear failure, not silently zero coords.
      expect(
        () => RouteIntent.fromJson(<String, dynamic>{
          'origin_latitude': 41.0,
          'origin_longitude': 28.0,
        }),
        throwsA(isA<TypeError>()),
      );
    });
  });
}
