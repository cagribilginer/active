// lib/features/ar_experience/data/services/place_details_service.dart
//
// Fetches rich place details from the Google Places (New) API and caches the
// result for the lifetime of the AR session.
//
// Migration note: the legacy implementation called three endpoints sequentially
// (Find Place → Place Details → Nearby Search fallback).  The New API always
// has the place_id available from the Nearby Search response, so a single GET
// to `places.googleapis.com/v1/places/{id}` is sufficient.  This halves the
// per-POI API cost: $17/1,000 → $4/1,000 (Place Details, New).

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:active/core/config/app_env.dart';
import 'package:active/features/places/domain/place_category.dart';

// ── New Places API endpoint ───────────────────────────────────────────────────

const _kPlacesBaseUrl = 'https://places.googleapis.com/v1/places';

/// Fields requested via `X-Goog-FieldMask`.  `regularOpeningHours` returns
/// the weekly schedule including `weekdayDescriptions` (equivalent to the
/// legacy `opening_hours.weekday_text` used by the "Closing Soon" logic).
const _kDetailFieldMask =
    'id,'
    'displayName,'
    'rating,'
    'userRatingCount,'
    'types,'
    'regularOpeningHours,'
    'priceLevel';

// ── Model ─────────────────────────────────────────────────────────────────────

class PlaceDetails {
  final String name;
  final double? rating;
  final int? userRatingsTotal;
  final List<String> types;
  final bool? isOpen;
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

  PlaceCategory get category => PlaceCategory.fromTypes(types);
  String get categoryLabel => category.label;

  PlaceDetails copyWith({
    String? name,
    double? rating,
    int? userRatingsTotal,
    List<String>? types,
    bool? isOpen,
    String? placeId,
    int? priceLevel,
    List<String>? openingWeekdayText,
    String? crowdLevel,
    String? recommendedPath,
  }) {
    return PlaceDetails(
      name:               name               ?? this.name,
      rating:             rating             ?? this.rating,
      userRatingsTotal:   userRatingsTotal   ?? this.userRatingsTotal,
      types:              types              ?? this.types,
      isOpen:             isOpen             ?? this.isOpen,
      placeId:            placeId            ?? this.placeId,
      priceLevel:         priceLevel         ?? this.priceLevel,
      openingWeekdayText: openingWeekdayText ?? this.openingWeekdayText,
      crowdLevel:         crowdLevel         ?? this.crowdLevel,
      recommendedPath:    recommendedPath    ?? this.recommendedPath,
    );
  }
}

// ── Service ───────────────────────────────────────────────────────────────────

class PlaceDetailsService {
  PlaceDetailsService._();

  /// Session-level cache keyed by `placeId`.
  static final Map<String, PlaceDetails> _cache = {};

  /// Fetches rich details (including [PlaceDetails.openingWeekdayText]) for
  /// the given POI from the Google Places (New) API.
  ///
  /// [placeId] is required — it is always available from the Nearby Search
  /// response (field `id`) so no Find Place resolution step is needed.
  /// [fallbackName] is used as the display name if the API returns an empty
  /// `displayName` (rare, but defensive).
  ///
  /// Results are session-cached so repeated taps on the same beacon are free.
  static Future<PlaceDetails?> fetch({
    required String placeId,
    String fallbackName = '',
  }) async {
    if (_cache.containsKey(placeId)) return _cache[placeId]!;

    final apiKey = resolvePlacesApiKey();
    if (apiKey.isEmpty) {
      debugPrint(
        '[PlaceDetails] AR_GEOSPATIAL_API_KEY missing — skipping enrichment',
      );
      return null;
    }

    try {
      final uri = Uri.parse('$_kPlacesBaseUrl/$placeId');
      final resp = await http
          .get(
            uri,
            headers: {
              'X-Goog-Api-Key': apiKey,
              'X-Goog-FieldMask': _kDetailFieldMask,
            },
          )
          .timeout(const Duration(seconds: 8));

      if (resp.statusCode != 200) {
        debugPrint(
          '[PlaceDetails] HTTP ${resp.statusCode} for $placeId',
        );
        return null;
      }

      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final details = _parse(body, fallbackName);
      debugPrint(
        '[PlaceDetails] ✓ $placeId  open=${details.isOpen}  '
        'hours=${details.openingWeekdayText.length} days',
      );
      _cache[placeId] = details;
      return details;
    } catch (e) {
      debugPrint('[PlaceDetails] fetch error for $placeId (non-fatal): $e');
      return null;
    }
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  static PlaceDetails _parse(Map<String, dynamic> body, String fallbackName) {
    final displayName    = body['displayName']         as Map<String, dynamic>?;
    final openingHours   = body['regularOpeningHours'] as Map<String, dynamic>?;

    return PlaceDetails(
      placeId:          body['id'] as String?,
      name:             displayName?['text'] as String? ?? fallbackName,
      rating:           (body['rating'] as num?)?.toDouble(),
      userRatingsTotal: (body['userRatingCount'] as num?)?.toInt(),
      types:            (body['types'] as List<dynamic>?)?.cast<String>() ?? const [],
      isOpen:           openingHours?['openNow'] as bool?,
      priceLevel:       _parsePriceLevel(body['priceLevel'] as String?),
      openingWeekdayText:
          (openingHours?['weekdayDescriptions'] as List<dynamic>?)
              ?.cast<String>() ??
          const [],
    );
  }

  static int? _parsePriceLevel(String? level) {
    switch (level) {
      case 'PRICE_LEVEL_FREE':           return 0;
      case 'PRICE_LEVEL_INEXPENSIVE':    return 1;
      case 'PRICE_LEVEL_MODERATE':       return 2;
      case 'PRICE_LEVEL_EXPENSIVE':      return 3;
      case 'PRICE_LEVEL_VERY_EXPENSIVE': return 4;
      default:                           return null;
    }
  }

  /// Clears the session cache (call when the AR session resets).
  static void clearCache() => _cache.clear();
}
