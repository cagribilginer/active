import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Result of a routing request between two points.
class RouteResult {
  final String encodedPolyline;
  final int distanceMeters;
  final int durationSeconds;
  final List<LatLng> polylinePoints;

  /// Human-readable label for the destination (e.g. a POI name).  Optional
  /// because some upstream sources (legacy proxy) don't surface it. The AR
  /// mini-map renders it in the ETA strip when present.
  final String? destinationName;

  const RouteResult({
    required this.encodedPolyline,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.polylinePoints,
    this.destinationName,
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
      destinationName: json['destinationName'] as String?,
    );
  }

  RouteResult copyWith({
    String? encodedPolyline,
    int? distanceMeters,
    int? durationSeconds,
    List<LatLng>? polylinePoints,
    String? destinationName,
  }) {
    return RouteResult(
      encodedPolyline: encodedPolyline ?? this.encodedPolyline,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      polylinePoints: polylinePoints ?? this.polylinePoints,
      destinationName: destinationName ?? this.destinationName,
    );
  }

  RouteResult copyWithPoints(List<LatLng> points) =>
      copyWith(polylinePoints: points);
}
