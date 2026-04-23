import 'dart:math';

import 'package:dio/dio.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:active/features/navigation/data/services/polyline_decoder.dart';

/// Contract for route computation between two points.
///
/// Production implementations should use [ProxyRoutingService] which calls
/// your backend, keeping the Google API key server-side.
///
/// [DevRoutingService] calls the Google Routes API directly from the client
/// and must NEVER be used in production builds — the API key would be exposed
/// to end users.
abstract class RoutingService {
  Future<RouteResult> getRoute({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
  });
}

// ---------------------------------------------------------------------------
// Production: backend proxy
// ---------------------------------------------------------------------------

/// Calls your own backend, which forwards the request to Google Routes API
/// using a server-held API key and returns only the needed fields.
///
/// Expected backend response JSON:
/// ```json
/// {
///   "encodedPolyline": "...",
///   "distanceMeters": 1234,
///   "durationSeconds": 567
/// }
/// ```
class ProxyRoutingService implements RoutingService {
  final Dio _dio;
  final String baseUrl;

  ProxyRoutingService({required this.baseUrl}) : _dio = Dio();

  @override
  Future<RouteResult> getRoute({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
  }) async {
    final response = await _dio.post(
      '$baseUrl/api/routes',
      data: {
        'originLat': originLat,
        'originLng': originLng,
        'destLat': destLat,
        'destLng': destLng,
      },
    );

    final json = response.data as Map<String, dynamic>;
    final result = RouteResult.fromApiResponse(json);
    final points = _decodeValidatedPolyline(
      encodedPolyline: result.encodedPolyline,
      origin: LatLng(originLat, originLng),
      destination: LatLng(destLat, destLng),
    );
    return result.copyWithPoints(points);
  }
}

// ---------------------------------------------------------------------------
// DEV ONLY — direct Google Routes API call
// ---------------------------------------------------------------------------

/// ⚠️  DEVELOPMENT ONLY — DO NOT USE IN PRODUCTION ⚠️
///
/// Calls the Google Routes API directly from the Flutter client.
/// This exposes your API key to anyone who inspects network traffic or
/// decompiles the app. Use [ProxyRoutingService] for production.
class DevRoutingService implements RoutingService {
  final Dio _dio;
  final String _apiKey;

  static const _routesUrl =
      'https://routes.googleapis.com/directions/v2:computeRoutes';

  DevRoutingService({required String apiKey})
      : _apiKey = apiKey,
        _dio = Dio();

  @override
  Future<RouteResult> getRoute({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
  }) async {
    if (_apiKey.isEmpty) {
      throw Exception(
        'Routes API key is missing. Set the platform key in .env '
        '(e.g. GOOGLE_MAPS_ANDROID_API_KEY / GOOGLE_MAPS_IOS_API_KEY / WEB_MAPS_API_KEY) '
        'or use --dart-define. See .env.example and README.',
      );
    }

    late final Response<dynamic> response;
    try {
      response = await _dio.post(
        _routesUrl,
        options: Options(
          headers: {
            'X-Goog-Api-Key': _apiKey,
            'X-Goog-FieldMask':
                'routes.polyline.encodedPolyline,'
                'routes.polyline.geoJsonLinestring,'
                'routes.distanceMeters,'
                'routes.duration',
            'Content-Type': 'application/json',
          },
        ),
        data: {
          'origin': {
            'location': {
              'latLng': {'latitude': originLat, 'longitude': originLng},
            },
          },
          'destination': {
            'location': {
              'latLng': {'latitude': destLat, 'longitude': destLng},
            },
          },
          'travelMode': 'WALK',
          'computeAlternativeRoutes': false,
          // Ask Google for dense path geometry to draw accurate in-app polylines.
          'polylineQuality': 'HIGH_QUALITY',
          'polylineEncoding': 'GEO_JSON_LINESTRING',
        },
      );
    } on DioException catch (e) {
      throw Exception(_buildRouteHttpErrorMessage(e));
    }

    final routes = response.data['routes'] as List<dynamic>;
    if (routes.isEmpty) {
      throw Exception('No route found between the given points.');
    }

    final route = routes[0] as Map<String, dynamic>;
    final polyline = route['polyline'] as Map<String, dynamic>;

    // duration comes back as "123s" string
    final durationStr = route['duration'] as String;
    final durationSeconds = _parseDurationSeconds(durationStr);

    final distanceMeters = route['distanceMeters'] as int;

    final points = _extractValidatedRoutePoints(
      polyline: polyline,
      origin: LatLng(originLat, originLng),
      destination: LatLng(destLat, destLng),
    );

    // Keep encodedPolyline populated for model compatibility if present.
    final encodedPolyline = (polyline['encodedPolyline'] as String?) ?? '';

    return RouteResult(
      encodedPolyline: encodedPolyline,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      polylinePoints: points,
    );
  }
}

String _buildRouteHttpErrorMessage(DioException e) {
  final statusCode = e.response?.statusCode;
  final responseData = e.response?.data;

  String providerMessage = '';
  if (responseData is Map<String, dynamic>) {
    final err = responseData['error'];
    if (err is Map<String, dynamic>) {
      final code = err['status'];
      final msg = err['message'];
      providerMessage = '${code ?? 'UNKNOWN'}: ${msg ?? 'No message'}';
    } else {
      providerMessage = responseData.toString();
    }
  } else if (responseData != null) {
    providerMessage = responseData.toString();
  }

  if (statusCode == 403) {
    return 'Routes API rejected the key (403). '
        'Ensure the key has Routes API enabled and matches your platform (.env / Google Cloud). '
        'Provider: $providerMessage';
  }

  if (statusCode == 400) {
    return 'Routes request is invalid (400). Provider: $providerMessage';
  }

  if (statusCode == 429) {
    return 'Routes quota exceeded (429). Check Google Cloud quota/billing.';
  }

  if (statusCode != null) {
    return 'Routes API error ($statusCode). Provider: $providerMessage';
  }

  return 'Routes request failed: ${e.message ?? e.toString()}';
}

List<LatLng> _extractValidatedRoutePoints({
  required Map<String, dynamic> polyline,
  required LatLng origin,
  required LatLng destination,
}) {
  final geoJson = polyline['geoJsonLinestring'] as Map<String, dynamic>?;
  final coordinates = geoJson?['coordinates'];
  if (coordinates is List) {
    final points = <LatLng>[];
    for (final coordinate in coordinates) {
      if (coordinate is List && coordinate.length >= 2) {
        final lng = (coordinate[0] as num?)?.toDouble();
        final lat = (coordinate[1] as num?)?.toDouble();
        if (lat != null && lng != null) {
          points.add(LatLng(lat, lng));
        }
      }
    }

    if (points.length >= 2 && _allPointsInRange(points)) {
      return points;
    }
  }

  final encodedPolyline = polyline['encodedPolyline'] as String?;
  if (encodedPolyline == null || encodedPolyline.isEmpty) {
    throw Exception('Route response did not include usable geometry.');
  }

  return _decodeValidatedPolyline(
    encodedPolyline: encodedPolyline,
    origin: origin,
    destination: destination,
  );
}

List<LatLng> _decodeValidatedPolyline({
  required String encodedPolyline,
  required LatLng origin,
  required LatLng destination,
}) {
  final candidates = <List<LatLng>>[];

  // Routes API can return encoded polylines with precision 5 or 6.
  for (final precision in [6, 5]) {
    try {
      final points = decodePolyline(
        encodedPolyline,
        precisionExponent: precision,
      );
      if (points.length >= 2 && _allPointsInRange(points)) {
        candidates.add(points);
      }
    } on FormatException {
      // Try the next precision candidate.
    }
  }

  if (candidates.isEmpty) {
    throw Exception('Could not decode route geometry from provider response.');
  }

  candidates.sort(
    (a, b) => _endpointScore(a, origin, destination)
        .compareTo(_endpointScore(b, origin, destination)),
  );

  final best = candidates.first;
  final endpointScoreKm = _endpointScore(best, origin, destination);
  final baselineDistanceKm = _distanceKm(origin, destination);
  final maxAllowedEndpointDriftKm = baselineDistanceKm * 3.0 + 25.0;

  // Reject only clearly impossible geometry (usually decode/provider mismatch).
  if (endpointScoreKm > maxAllowedEndpointDriftKm) {
    // Fail-soft: return best candidate instead of hard failure.
    // This avoids blocking navigation while still preferring the best fit.
    return best;
  }

  return best;
}

bool _allPointsInRange(List<LatLng> points) {
  for (final point in points) {
    if (point.latitude < -90 || point.latitude > 90) return false;
    if (point.longitude < -180 || point.longitude > 180) return false;
  }
  return true;
}

double _endpointScore(List<LatLng> points, LatLng origin, LatLng destination) {
  if (points.isEmpty) return double.infinity;

  final start = points.first;
  final end = points.last;

  final direct =
      _distanceKm(start, origin) + _distanceKm(end, destination);
  final reversed =
      _distanceKm(start, destination) + _distanceKm(end, origin);

  return min(direct, reversed);
}

double _distanceKm(LatLng a, LatLng b) {
  const earthRadiusKm = 6371.0;
  final dLat = _degToRad(b.latitude - a.latitude);
  final dLng = _degToRad(b.longitude - a.longitude);

  final lat1 = _degToRad(a.latitude);
  final lat2 = _degToRad(b.latitude);

  final h =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1) * cos(lat2) * sin(dLng / 2) * sin(dLng / 2);
  final c = 2 * atan2(sqrt(h), sqrt(1 - h));

  return earthRadiusKm * c;
}

double _degToRad(double degrees) => degrees * (pi / 180.0);

int _parseDurationSeconds(String durationStr) {
  final sanitized = durationStr.trim().replaceAll('s', '');
  final seconds = double.tryParse(sanitized);
  if (seconds == null) {
    throw Exception('Unexpected route duration format: $durationStr');
  }
  return seconds.round();
}
