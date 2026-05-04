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

  PlacesService({required String apiKey}) : _apiKey = apiKey, _dio = Dio();

  /// Fetches nearby places within [radiusMeters] of the given [lat]/[lng].
  ///
  /// By default, fetches **only the first page** (up to 20 results) for the
  /// fastest time-to-first-results.
  ///
  /// When [maxPages] > 1, follows `next_page_token` pagination (up to 3 pages /
  /// 60 results per call). Google mandates a short delay before each subsequent
  /// page token becomes active; we wait [_pageTokenDelay] between requests.
  ///
  /// Each returned [PlaceModel] has [PlaceModel.distanceKm] pre-calculated
  /// from the user's location so AR beacons can sort/filter instantly.
  Future<List<PlaceModel>> fetchNearby({
    required double lat,
    required double lng,
    int radiusMeters = 1000,
    String? type,
    int maxPages = 1,
  }) async {
    if (_apiKey.isEmpty) {
      throw Exception(
        'Places API key is missing. Set PLACES_API_KEY (preferred) or '
        'GOOGLE_MAPS_ANDROID_API_KEY / GOOGLE_MAPS_IOS_API_KEY in your .env '
        'and ensure Places API is enabled in Google Cloud Console.',
      );
    }

    final allResults = <Map<String, dynamic>>[];
    String? nextPageToken;

    // Google Places Nearby Search returns at most 20 results per page and up
    // to 3 pages (60 total). We exhaust all pages so dense areas like Taksim
    // are not silently clipped at the first-page limit.
    final pagesToFetch = maxPages.clamp(1, 3);
    for (int page = 0; page < pagesToFetch; page++) {
      if (page > 0 && nextPageToken == null) break;

      // Google requires a short delay before a page token becomes active.
      if (page > 0) {
        await Future<void>.delayed(_pageTokenDelay);
      }

      late final Response<dynamic> response;
      try {
        final params = <String, dynamic>{
          'key': _apiKey,
          if (nextPageToken != null)
            'pagetoken': nextPageToken
          else ...{
            'location': '$lat,$lng',
            'radius': radiusMeters,
            if (type != null && type.isNotEmpty) 'type': type,
          },
        };
        response = await _dio.get(_nearbySearchUrl, queryParameters: params);
      } on DioException catch (e) {
        throw Exception('Places request failed: ${e.message ?? e.toString()}');
      }

      final data = response.data as Map<String, dynamic>;
      final status = data['status'] as String? ?? 'UNKNOWN';

      if (status == 'ZERO_RESULTS') break;
      if (status == 'INVALID_REQUEST' && page > 0) {
        // Page token not yet valid — retry once after an extra delay.
        await Future<void>.delayed(_pageTokenDelay);
        continue;
      }
      if (status != 'OK') {
        final errorMessage = data['error_message'] as String? ?? '';
        throw Exception('Places API error [$status]: $errorMessage');
      }

      final pageResults = (data['results'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      allResults.addAll(pageResults);

      nextPageToken = data['next_page_token'] as String?;
    }

    return allResults.map((json) {
      final place = PlaceModel.fromJson(json);
      final dist = _distanceKm(lat, lng, place.lat, place.lng);
      return place.withDistance(dist);
    }).toList();
  }

  /// Minimum wait between paginated requests. Google's documentation says
  /// the page token may not be valid immediately; 2 s is the recommended
  /// minimum, 2.5 s adds a small buffer for high-latency connections.
  static const _pageTokenDelay = Duration(milliseconds: 2500);
}

double _distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const earthRadiusKm = 6371.0;
  final dLat = _toRad(lat2 - lat1);
  final dLng = _toRad(lng2 - lng1);
  final a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(_toRad(lat1)) * cos(_toRad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return earthRadiusKm * 2 * atan2(sqrt(a), sqrt(1 - a));
}

double _toRad(double degrees) => degrees * pi / 180;
