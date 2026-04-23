import 'dart:math';

import 'package:dio/dio.dart';

import 'package:active/features/places/data/models/place_model.dart';

/// Calls the Google Places Nearby Search API directly from the client.
///
/// ⚠️  DEVELOPMENT ONLY — the API key is visible in network traffic.
/// For production, route this through your backend proxy.
class PlacesService {
  static const _nearbySearchUrl =
      'https://maps.googleapis.com/maps/api/place/nearbysearch/json';

  final String _apiKey;
  final Dio _dio;

  PlacesService({required String apiKey})
      : _apiKey = apiKey,
        _dio = Dio();

  /// Fetches nearby places within [radiusMeters] of the given [lat]/[lng].
  ///
  /// Each returned [PlaceModel] has [PlaceModel.distanceKm] pre-calculated
  /// from the user's location so AR beacons can sort/filter instantly.
  Future<List<PlaceModel>> fetchNearby({
    required double lat,
    required double lng,
    int radiusMeters = 1000,
    String? type,
  }) async {
    if (_apiKey.isEmpty) {
      throw Exception(
        'Places API key is missing. Set PLACES_API_KEY (preferred) or '
        'GOOGLE_MAPS_ANDROID_API_KEY / GOOGLE_MAPS_IOS_API_KEY in your .env '
        'and ensure Places API is enabled in Google Cloud Console.',
      );
    }

    late final Response<dynamic> response;
    try {
      response = await _dio.get(
        _nearbySearchUrl,
        queryParameters: {
          'location': '$lat,$lng',
          'radius': radiusMeters,
          'key': _apiKey,
          if (type != null && type.isNotEmpty) 'type': type,
        },
      );
    } on DioException catch (e) {
      throw Exception('Places request failed: ${e.message ?? e.toString()}');
    }

    final data = response.data as Map<String, dynamic>;
    final status = data['status'] as String? ?? 'UNKNOWN';

    if (status != 'OK' && status != 'ZERO_RESULTS') {
      final errorMessage = data['error_message'] as String? ?? '';
      throw Exception('Places API error [$status]: $errorMessage');
    }

    final results = (data['results'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    return results.map((json) {
      final place = PlaceModel.fromJson(json);
      final dist = _distanceKm(lat, lng, place.lat, place.lng);
      return place.withDistance(dist);
    }).toList();
  }
}

double _distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const earthRadiusKm = 6371.0;
  final dLat = _toRad(lat2 - lat1);
  final dLng = _toRad(lng2 - lng1);
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(_toRad(lat1)) * cos(_toRad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return earthRadiusKm * 2 * atan2(sqrt(a), sqrt(1 - a));
}

double _toRad(double degrees) => degrees * pi / 180;
