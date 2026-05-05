import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import 'package:active/features/places/data/models/place_model.dart';

/// Calls the Google Places (New) API — `places:searchNearby` endpoint.
///
/// ⚠️  DEVELOPMENT ONLY — the API key is visible in network traffic.
/// For production, route this through your backend proxy.
///
/// Migration note: this service previously called the legacy
/// `maps.googleapis.com/maps/api/place/nearbysearch/json` endpoint.
/// The New Places API is ~4.5× cheaper ($7 vs $32 per 1,000 calls) and
/// supports `includedTypes` arrays, allowing multiple place categories to be
/// fetched in a single request.  Enable "Places API (New)" (not the legacy
/// "Places API") in Google Cloud Console for the key in use.
class PlacesService {
  static const _searchNearbyUrl =
      'https://places.googleapis.com/v1/places:searchNearby';

  /// Field mask sent via `X-Goog-FieldMask` header.  Only listed fields are
  /// returned and billed, keeping each call as cheap as possible.
  /// Includes `regularOpeningHours` for full weekly schedule so opening status
  /// tags ("Open", "Closed", "Opening Soon", "Closing Soon") can be rendered
  /// immediately without requiring separate Details API calls per place.
  static const _fieldMask =
      'places.id,'
      'places.displayName,'
      'places.location,'
      'places.rating,'
      'places.userRatingCount,'
      'places.currentOpeningHours.openNow,'
      'places.regularOpeningHours,'
      'places.priceLevel,'
      'places.types';

  final String _apiKey;
  final Dio _dio;

  PlacesService({required String apiKey}) : _apiKey = apiKey, _dio = Dio();

  /// Fetches nearby places within [radiusMeters] of [lat]/[lng].
  ///
  /// [types] is passed as `includedTypes` — the New Places API returns venues
  /// matching **any** of the listed types.  Grouping related categories in a
  /// single call (e.g. `['restaurant','cafe','bakery']`) reduces the total
  /// request count compared to the legacy approach of one call per type.
  ///
  /// Returns up to 20 results (hard limit per New Places API request).
  Future<List<PlaceModel>> fetchNearby({
    required double lat,
    required double lng,
    int radiusMeters = 500,
    List<String> types = const [],
  }) async {
    if (_apiKey.isEmpty) {
      throw Exception(
        'Places API key is missing. Set PLACES_API_KEY in your .env '
        'and ensure "Places API (New)" is enabled in Google Cloud Console.',
      );
    }

    final body = <String, dynamic>{
      'maxResultCount': 20,
      'locationRestriction': {
        'circle': {
          'center': {'latitude': lat, 'longitude': lng},
          'radius': radiusMeters.toDouble(),
        },
      },
      'rankPreference': 'POPULARITY',
      if (types.isNotEmpty) 'includedTypes': types,
    };

    late final Response<dynamic> response;
    try {
      response = await _dio.post(
        _searchNearbyUrl,
        data: jsonEncode(body),
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': _apiKey,
            'X-Goog-FieldMask': _fieldMask,
          },
        ),
      );
    } on DioException catch (e) {
      throw Exception('Places request failed: ${e.message ?? e.toString()}');
    }

    final data = response.data as Map<String, dynamic>;
    final rawPlaces = (data['places'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    return rawPlaces.map((json) {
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
  final a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(_toRad(lat1)) * cos(_toRad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return earthRadiusKm * 2 * atan2(sqrt(a), sqrt(1 - a));
}

double _toRad(double degrees) => degrees * pi / 180;
