// lib/features/ar_experience/data/services/place_details_service.dart
//
// Fetches live Place details from the Google Places API (Find Place endpoint)
// and caches the result for the lifetime of the AR session.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:active/core/config/app_env.dart';
import 'package:active/features/places/domain/place_category.dart';

// ── API endpoints ─────────────────────────────────────────────────────────────

const _kFindPlaceUrl  = 'https://maps.googleapis.com/maps/api/place/findplacefromtext/json';
const _kDetailsUrl    = 'https://maps.googleapis.com/maps/api/place/details/json';
const _kNearbyUrl     = 'https://maps.googleapis.com/maps/api/place/nearbysearch/json';

// ── Model ─────────────────────────────────────────────────────────────────────

class PlaceDetails {
  final String  name;
  final double? rating;
  final int?    userRatingsTotal;
  final List<String> types;
  final bool?   isOpen;
  final String? placeId;

  /// Google "price_level" 0–4, when present.  Rendered as `$$$$`.
  final int? priceLevel;

  /// Weekly opening-hours strings (one per weekday) returned by the Places
  /// Details endpoint.  Empty list when not provided by the source.
  final List<String> openingWeekdayText;

  /// Estimated crowd level shown in the bottom info pill ("Low", "Moderate", "High").
  final String? crowdLevel;

  /// Short safety / path recommendation shown in the bottom info pill.
  final String? recommendedPath;

  const PlaceDetails({
    required this.name,
    this.rating,
    this.userRatingsTotal,
    this.types = const [],
    this.isOpen,
    this.placeId,
    this.priceLevel,
    this.openingWeekdayText = const [],
    this.crowdLevel,
    this.recommendedPath,
  });

  /// Category-Driven Discovery pillar for this place.
  PlaceCategory get category => PlaceCategory.fromTypes(types);

  /// Human-readable category label (delegates to [PlaceCategory.label]).
  String get categoryLabel => category.label;

  PlaceDetails copyWith({
    String?       name,
    double?       rating,
    int?          userRatingsTotal,
    List<String>? types,
    bool?         isOpen,
    String?       placeId,
    int?          priceLevel,
    List<String>? openingWeekdayText,
    String?       crowdLevel,
    String?       recommendedPath,
  }) {
    return PlaceDetails(
      name               : name               ?? this.name,
      rating             : rating             ?? this.rating,
      userRatingsTotal   : userRatingsTotal   ?? this.userRatingsTotal,
      types              : types              ?? this.types,
      isOpen             : isOpen             ?? this.isOpen,
      placeId            : placeId            ?? this.placeId,
      priceLevel         : priceLevel         ?? this.priceLevel,
      openingWeekdayText : openingWeekdayText ?? this.openingWeekdayText,
      crowdLevel         : crowdLevel         ?? this.crowdLevel,
      recommendedPath    : recommendedPath    ?? this.recommendedPath,
    );
  }

}

// ── Service ───────────────────────────────────────────────────────────────────

class PlaceDetailsService {
  PlaceDetailsService._();

  /// Session-level cache: keyed by `placeId` when known, else by query string.
  static final Map<String, PlaceDetails> _cache = {};

  /// Fetches rich details (including [PlaceDetails.openingWeekdayText]) for
  /// the given POI from Google Places APIs.
  ///
  /// Strategy:
  ///   1. **Place Details API** — called directly when [placeId] is supplied,
  ///      or after resolving it via Find Place otherwise.  This is the only
  ///      Google Places endpoint that returns `opening_hours.weekday_text`,
  ///      which powers the "Closing Soon" / "Opening Soon" 30-minute logic.
  ///   2. **Find Place** — resolves `place_id` from [query] + location bias
  ///      when [placeId] is not already known.
  ///   3. **Nearby Search fallback** — used when both of the above fail; gives
  ///      basic fields (`open_now`, rating) without weekday hours.
  ///
  /// Results are session-cached so repeated taps on the same beacon are free.
  /// Pass [placeId] whenever it is already known to skip the Find Place hop.
  static Future<PlaceDetails?> fetch({
    required String query,
    required double lat,
    required double lng,
    String? placeId,
  }) async {
    // Use placeId as cache key when known — it's the canonical stable handle.
    final cacheKey = placeId ?? query;
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;

    final apiKey = resolvePlacesApiKey();
    if (apiKey.isEmpty) {
      debugPrint('[PlaceDetails] No Places API key — skipping enrichment');
      return null;
    }

    try {
      // ── Step 1: Resolve placeId if not already provided ───────────────────
      String? resolvedId = placeId;
      if (resolvedId == null) {
        resolvedId = await _findPlaceId(
          query: query, lat: lat, lng: lng, apiKey: apiKey,
        );
        debugPrint('[PlaceDetails] findplacefromtext → placeId=$resolvedId');
      }

      // ── Step 2: Place Details API (returns weekday_text) ──────────────────
      if (resolvedId != null) {
        final details = await _fetchByPlaceId(
          placeId: resolvedId, apiKey: apiKey, fallbackName: query,
        );
        if (details != null) {
          debugPrint(
            '[PlaceDetails] ✓ Details API  ${details.name}  '
            'open=${details.isOpen}  '
            'hours=${details.openingWeekdayText.length} days',
          );
          _cache[cacheKey] = details;
          return details;
        }
        debugPrint('[PlaceDetails] Details API returned null — trying Nearby fallback');
      }

      // ── Step 3: Nearby Search fallback (no weekday_text, but has open_now) ─
      final details = await _nearbySearchFallback(
        query: query, lat: lat, lng: lng, apiKey: apiKey,
      );
      if (details != null) {
        debugPrint(
          '[PlaceDetails] ✓ Nearby fallback  ${details.name}  '
          'open=${details.isOpen}',
        );
        _cache[cacheKey] = details;
      }
      return details;
    } catch (e) {
      debugPrint('[PlaceDetails] fetch error (non-fatal): $e');
      return null;
    }
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  /// Resolves a `place_id` from the Find Place endpoint (only requests the
  /// `place_id` field to minimise quota usage).
  static Future<String?> _findPlaceId({
    required String query,
    required double lat,
    required double lng,
    required String apiKey,
  }) async {
    final uri = Uri.parse(_kFindPlaceUrl).replace(queryParameters: {
      'input'       : query,
      'inputtype'   : 'textquery',
      'fields'      : 'place_id',
      'locationbias': 'circle:300@$lat,$lng',
      'key'         : apiKey,
    });
    final resp = await http.get(uri).timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) return null;
    final body       = jsonDecode(resp.body) as Map<String, dynamic>;
    final candidates = body['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return null;
    return (candidates.first as Map<String, dynamic>)['place_id'] as String?;
  }

  /// Calls the Place Details API for [placeId] and parses the response.
  /// Returns `null` when the API returns a non-OK status.
  static Future<PlaceDetails?> _fetchByPlaceId({
    required String placeId,
    required String apiKey,
    required String fallbackName,
  }) async {
    final uri = Uri.parse(_kDetailsUrl).replace(queryParameters: {
      'place_id': placeId,
      'fields'  : 'name,rating,user_ratings_total,types,opening_hours,price_level,place_id',
      'key'     : apiKey,
    });
    final resp = await http.get(uri).timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) return null;
    final body   = jsonDecode(resp.body) as Map<String, dynamic>;
    final status = body['status'] as String? ?? 'UNKNOWN';
    if (status != 'OK') {
      debugPrint('[PlaceDetails] Details API status: $status');
      return null;
    }
    final result = body['result'] as Map<String, dynamic>?;
    if (result == null) return null;
    return _parseCandidate(result, fallbackName);
  }

  /// Nearby Search fallback: supplies `open_now` + basic fields when the
  /// Place Details call fails.  Does NOT return `weekday_text`.
  static Future<PlaceDetails?> _nearbySearchFallback({
    required String query,
    required double lat,
    required double lng,
    required String apiKey,
  }) async {
    final uri = Uri.parse(_kNearbyUrl).replace(queryParameters: {
      'location': '$lat,$lng',
      'radius'  : '50',
      'keyword' : query,
      'key'     : apiKey,
    });
    final resp = await http.get(uri).timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) return null;
    final body    = jsonDecode(resp.body) as Map<String, dynamic>;
    final results = body['results'] as List<dynamic>?;
    if (results == null || results.isEmpty) return null;
    return _parseCandidate(results.first as Map<String, dynamic>, query);
  }

  /// Parses a raw Place API result / candidate map into a [PlaceDetails].
  static PlaceDetails _parseCandidate(Map<String, dynamic> c, String fallbackName) {
    final hours = c['opening_hours'] as Map<String, dynamic>?;
    return PlaceDetails(
      name              : (c['name'] as String?)              ?? fallbackName,
      rating            : (c['rating'] as num?)?.toDouble(),
      userRatingsTotal  : (c['user_ratings_total'] as num?)?.toInt(),
      types             : (c['types'] as List<dynamic>?)?.cast<String>() ?? const [],
      isOpen            : hours?['open_now'] as bool?,
      placeId           : c['place_id'] as String?,
      priceLevel        : (c['price_level'] as num?)?.toInt(),
      // weekday_text is populated by Place Details API; absent from Find Place
      // and Nearby Search responses.
      openingWeekdayText:
          (hours?['weekday_text'] as List<dynamic>?)?.cast<String>() ?? const [],
    );
  }

  /// Clears the session cache (call when the AR session resets).
  static void clearCache() => _cache.clear();
}
