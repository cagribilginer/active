import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Result of a routing request between two points.
class RouteResult {
  final String encodedPolyline;
  final int distanceMeters;
  final int durationSeconds;
  final List<LatLng> polylinePoints;

  const RouteResult({
    required this.encodedPolyline,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.polylinePoints,
  });

  double get distanceKm => distanceMeters / 1000.0;

  Duration get duration => Duration(seconds: durationSeconds);

  DateTime get eta => DateTime.now().add(duration);

  factory RouteResult.fromApiResponse(Map<String, dynamic> json) {
    return RouteResult(
      encodedPolyline: json['encodedPolyline'] as String,
      distanceMeters: json['distanceMeters'] as int,
      durationSeconds: json['durationSeconds'] as int,
      polylinePoints: const [],
    );
  }

  RouteResult copyWithPoints(List<LatLng> points) {
    return RouteResult(
      encodedPolyline: encodedPolyline,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      polylinePoints: points,
    );
  }
}
