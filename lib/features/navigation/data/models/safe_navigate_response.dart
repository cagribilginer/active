import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:active/features/navigation/data/services/polyline_decoder.dart';
import 'package:active/models/safety_assessment.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// A single route entry from the backend /v1/navigate endpoint,
/// including safety scoring.
class RouteSegmentModel {
  const RouteSegmentModel({
    required this.encodedPolyline,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.safetyScore,
    required this.safetyReasoning,
    required this.riskFactors,
    required this.positiveFactors,
  });

  final String encodedPolyline;
  final int distanceMeters;
  final int durationSeconds;
  final int safetyScore;
  final String safetyReasoning;
  final List<String> riskFactors;
  final List<String> positiveFactors;

  factory RouteSegmentModel.fromJson(Map<String, dynamic> json) {
    return RouteSegmentModel(
      encodedPolyline: json['encoded_polyline'] as String? ?? '',
      distanceMeters: json['distance_meters'] as int? ?? 0,
      durationSeconds: json['duration_seconds'] as int? ?? 0,
      safetyScore: json['safety_score'] as int? ?? 100,
      safetyReasoning: json['safety_reasoning'] as String? ?? '',
      riskFactors: _parseStringList(json['risk_factors']),
      positiveFactors: _parseStringList(json['positive_factors']),
    );
  }

  /// Decode the encoded polyline and return a [RouteResult] with points.
  ///
  /// When [origin] and [destination] are provided, the decoder tries both
  /// precision 5 and 6 and picks whichever yields endpoints closest to the
  /// expected coordinates. This avoids drawing routes through buildings when
  /// the backend returns a precision-6 polyline.
  ///
  /// [destinationName] is sourced from the enclosing [SafeNavigateResponse]
  /// (or, for chat-driven routes, from the route intent) and is threaded into
  /// the resulting [RouteResult] so the mini-map ETA pill can render the POI
  /// label. Pass `null` (the default) when no friendly name is available.
  RouteResult toRouteResult({
    LatLng? origin,
    LatLng? destination,
    String? destinationName,
  }) {
    List<LatLng> points = const [];
    if (origin != null && destination != null) {
      points = decodePolylineWithValidation(
        encoded: encodedPolyline,
        origin: origin,
        destination: destination,
      );
    } else {
      try {
        points = decodePolyline(encodedPolyline, precisionExponent: 5);
      } catch (_) {}
    }
    return RouteResult(
      encodedPolyline: encodedPolyline,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      polylinePoints: points,
      destinationName: destinationName,
    );
  }

  SafetyAssessment toSafetyAssessment() {
    return SafetyAssessment(
      safetyScore: safetyScore,
      confidence: 80,
      reasoning: safetyReasoning,
      riskFactors: riskFactors,
      positiveFactors: positiveFactors,
    );
  }
}

/// Full response from POST /v1/navigate.
class SafeNavigateResponse {
  const SafeNavigateResponse({
    required this.primaryRoute,
    required this.alternatives,
    required this.origin,
    required this.destination,
    required this.destinationName,
    required this.travelMode,
    required this.processingTimeMs,
  });

  final RouteSegmentModel primaryRoute;
  final List<RouteSegmentModel> alternatives;
  final List<double> origin;
  final List<double> destination;
  final String destinationName;
  final String travelMode;
  final int processingTimeMs;

  factory SafeNavigateResponse.fromJson(Map<String, dynamic> json) {
    return SafeNavigateResponse(
      primaryRoute: RouteSegmentModel.fromJson(
        json['primary_route'] as Map<String, dynamic>,
      ),
      alternatives: (json['alternatives'] as List<dynamic>? ?? [])
          .map((e) => RouteSegmentModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      origin: _parseCoords(json['origin']),
      destination: _parseCoords(json['destination']),
      destinationName: json['destination_name'] as String? ?? '',
      travelMode: json['travel_mode'] as String? ?? 'walk',
      processingTimeMs: json['processing_time_ms'] as int? ?? 0,
    );
  }

  LatLng get originLatLng => LatLng(origin[0], origin[1]);
  LatLng get destinationLatLng => LatLng(destination[0], destination[1]);
}

/// Destination hint surfaced when the user asked for a route via chat but
/// safety routing is disabled. The frontend uses this to invoke its direct
/// (Google) routing service and draw a plain polyline on the minimap.
class RouteIntent {
  const RouteIntent({
    required this.destinationLat,
    required this.destinationLng,
    this.originLat,
    this.originLng,
    this.destinationName = '',
    this.travelMode = 'walk',
  });

  final double destinationLat;
  final double destinationLng;
  final double? originLat;
  final double? originLng;
  final String destinationName;
  final String travelMode;

  factory RouteIntent.fromJson(Map<String, dynamic> json) {
    return RouteIntent(
      destinationLat: (json['destination_latitude'] as num).toDouble(),
      destinationLng: (json['destination_longitude'] as num).toDouble(),
      originLat: (json['origin_latitude'] as num?)?.toDouble(),
      originLng: (json['origin_longitude'] as num?)?.toDouble(),
      destinationName: json['destination_name'] as String? ?? '',
      travelMode: json['travel_mode'] as String? ?? 'walk',
    );
  }
}

List<String> _parseStringList(dynamic raw) {
  if (raw is! List) return const [];
  return raw.whereType<String>().toList();
}

List<double> _parseCoords(dynamic raw) {
  if (raw is List && raw.length >= 2) {
    return [
      (raw[0] as num).toDouble(),
      (raw[1] as num).toDouble(),
    ];
  }
  return [0.0, 0.0];
}
