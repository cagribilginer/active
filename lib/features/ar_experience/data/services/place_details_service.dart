// lib/features/ar_experience/data/services/place_details_service.dart
//
// Fetches live Place details from the Google Places API (Find Place endpoint)
// and caches the result for the lifetime of the AR session.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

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

  /// Maps the first recognised Google Place type to a human-readable category.
  String get categoryLabel {
    const typeMap = {
      'grocery_or_supermarket': 'Bakkal',
      'convenience_store'     : 'Bakkal',
      'supermarket'           : 'Süpermarket',
      'food'                  : 'Yiyecek & İçecek',
      'store'                 : 'Mağaza',
      'bakery'                : 'Fırın',
      'cafe'                  : 'Kafe',
      'restaurant'            : 'Restoran',
    };
    for (final t in types) {
      final label = typeMap[t];
      if (label != null) return label;
    }
    // Last-resort: prettify the first non-generic type.
    final meaningful = types.where((t) => t != 'establishment' && t != 'point_of_interest');
    if (meaningful.isNotEmpty) {
      return meaningful.first
          .split('_')
          .map((w) => w[0].toUpperCase() + w.substring(1))
          .join(' ');
    }
    return 'İşletme';
  }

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

  /// Seed data used when the API call fails or is skipped.
  static const PlaceDetails mutluFallback = PlaceDetails(
    name             : 'Mutlu Mini Market',
    rating           : 5.0,
    userRatingsTotal : 1,
    types            : ['convenience_store', 'store', 'establishment'],
    isOpen           : true,
    placeId          : null,
    crowdLevel       : 'Low',
    recommendedPath  : 'Straight & Safe',
  );
}

// ── Service ───────────────────────────────────────────────────────────────────

class PlaceDetailsService {
  PlaceDetailsService._();

  /// Session-level cache: one entry per place name query.
  static final Map<String, PlaceDetails> _cache = {};

  /// Fetches the latest details for the given POI from Google Places API.
  ///
  /// Strategy (two-step with automatic fallback):
  ///   1. **Find Place** — `findplacefromtext` with a 300 m circle bias.
  ///      Works well when the business is indexed under the exact query string.
  ///   2. **Nearby Search** — `nearbysearch` with keyword + type hint.
  ///      More reliable for small local shops that may be listed under a
  ///      slightly different name or only discoverable by proximity.
  ///
  /// Returns cached data if a previous call succeeded this session, or
  /// [PlaceDetails.mutluFallback] if both calls fail.
  static Future<PlaceDetails> fetch({
    required String query,
    required double lat,
    required double lng,
  }) async {
    if (_cache.containsKey(query)) return _cache[query]!;

    final apiKey = dotenv.env['WEB_MAPS_API_KEY'] ?? '';
    if (apiKey.isEmpty) {
      debugPrint('[PlaceDetails] No WEB_MAPS_API_KEY — using fallback data');
      return PlaceDetails.mutluFallback;
    }

    try {
      // ── Step 1: Find Place (circle:300 m bias) ─────────────────────────────
      final findUri = Uri.https(
        'maps.googleapis.com',
        '/maps/api/place/findplacefromtext/json',
        {
          'input'       : query,
          'inputtype'   : 'textquery',
          'fields'      : 'name,rating,user_ratings_total,types,opening_hours,price_level,place_id',
          'locationbias': 'circle:300@$lat,$lng',
          'key'         : apiKey,
        },
      );

      debugPrint('[PlaceDetails] findplacefromtext → $findUri');
      final findResp = await http.get(findUri).timeout(const Duration(seconds: 8));

      if (findResp.statusCode == 200) {
        final body       = jsonDecode(findResp.body) as Map<String, dynamic>;
        final candidates = body['candidates'] as List<dynamic>?;
        if (candidates != null && candidates.isNotEmpty) {
          final details = _parseCandidate(candidates.first as Map<String, dynamic>, query);
          debugPrint('[PlaceDetails] ✓ findplacefromtext  ${details.name}  '
              'rating=${details.rating}  types=${details.types.take(3).join(', ')}');
          _cache[query] = details;
          return details;
        }
        debugPrint('[PlaceDetails] findplacefromtext: no candidates — trying nearbysearch');
      } else {
        debugPrint('[PlaceDetails] findplacefromtext HTTP ${findResp.statusCode} — trying nearbysearch');
      }

      // ── Step 2: Nearby Search fallback (50 m radius, keyword match) ────────
      final nearbyUri = Uri.https(
        'maps.googleapis.com',
        '/maps/api/place/nearbysearch/json',
        {
          'location': '$lat,$lng',
          'radius'  : '50',
          'keyword' : query,
          'type'    : 'convenience_store',
          'key'     : apiKey,
        },
      );

      debugPrint('[PlaceDetails] nearbysearch → $nearbyUri');
      final nearbyResp = await http.get(nearbyUri).timeout(const Duration(seconds: 8));

      if (nearbyResp.statusCode == 200) {
        final body    = jsonDecode(nearbyResp.body) as Map<String, dynamic>;
        final results = body['results'] as List<dynamic>?;
        if (results != null && results.isNotEmpty) {
          final details = _parseCandidate(results.first as Map<String, dynamic>, query);
          debugPrint('[PlaceDetails] ✓ nearbysearch  ${details.name}  '
              'rating=${details.rating}  types=${details.types.take(3).join(', ')}');
          _cache[query] = details;
          return details;
        }
        debugPrint('[PlaceDetails] nearbysearch: no results — using fallback');
      } else {
        debugPrint('[PlaceDetails] nearbysearch HTTP ${nearbyResp.statusCode} — using fallback');
      }

      return PlaceDetails.mutluFallback;
    } catch (e) {
      debugPrint('[PlaceDetails] fetch error (non-fatal): $e');
      return PlaceDetails.mutluFallback;
    }
  }

  /// Converts a raw candidate / result map into a [PlaceDetails] object.
  static PlaceDetails _parseCandidate(Map<String, dynamic> c, String fallbackName) {
    final hours = c['opening_hours'] as Map<String, dynamic>?;
    return PlaceDetails(
      name              : (c['name'] as String?)        ?? fallbackName,
      rating            : (c['rating'] as num?)?.toDouble(),
      userRatingsTotal  : (c['user_ratings_total'] as num?)?.toInt(),
      types             : (c['types'] as List<dynamic>?)?.cast<String>() ?? const [],
      isOpen            : hours?['open_now'] as bool?,
      placeId           : c['place_id'] as String?,
      priceLevel        : (c['price_level'] as num?)?.toInt(),
      openingWeekdayText:
          (hours?['weekday_text'] as List<dynamic>?)?.cast<String>() ?? const [],
    );
  }

  /// Clears the session cache (call when AR session resets).
  static void clearCache() => _cache.clear();
}
