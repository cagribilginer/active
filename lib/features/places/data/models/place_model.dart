import 'package:active/features/places/domain/place_category.dart';

class PlaceModel {
  const PlaceModel({
    required this.placeId,
    required this.name,
    required this.lat,
    required this.lng,
    this.rating,
    this.userRatingsTotal,
    this.openNow,
    this.types = const [],
    this.priceLevel,
    this.distanceKm,
    this.openingWeekdayText = const [],
  });

  final String placeId;
  final String name;
  final double lat;
  final double lng;
  final double? rating;
  final int? userRatingsTotal;

  /// `true` / `false` when the API supplied `currentOpeningHours.openNow`;
  /// `null` when the venue has no hours data (common for newly-listed places).
  final bool? openNow;

  /// Google Place types — used by AR layer to derive a category label.
  final List<String> types;

  /// Google "price_level" 0–4, when present.
  final int? priceLevel;

  /// Distance from the user's location, populated after fetching.
  final double? distanceKm;

  /// Weekly opening-hours strings returned by the Places API
  /// `regularOpeningHours.weekdayDescriptions`, e.g.
  /// ["Monday: 9:00 AM – 10:00 PM", …]. Used to render "Closing Soon",
  /// "Opening Soon" status tags without requiring a second API call per place.
  final List<String> openingWeekdayText;

  PlaceCategory get category => PlaceCategory.fromTypes(types);

  PlaceModel withDistance(double km) => PlaceModel(
    placeId: placeId,
    name: name,
    lat: lat,
    lng: lng,
    rating: rating,
    userRatingsTotal: userRatingsTotal,
    openNow: openNow,
    types: types,
    priceLevel: priceLevel,
    distanceKm: km,
    openingWeekdayText: openingWeekdayText,
  );

  /// Parses a place entry from the **Google Places (New) API** response.
  ///
  /// New API schema differences from the legacy API:
  ///   • `id`                           (legacy: `place_id`)
  ///   • `displayName.text`             (legacy: `name`)
  ///   • `location.latitude/longitude`  (legacy: `geometry.location.lat/lng`)
  ///   • `userRatingCount`              (legacy: `user_ratings_total`)
  ///   • `currentOpeningHours.openNow`  (legacy: `opening_hours.open_now`)
  ///   • `priceLevel` as string enum    (legacy: integer 0–4)
  factory PlaceModel.fromJson(Map<String, dynamic> json) {
    final location        = json['location']             as Map<String, dynamic>?;
    final displayName     = json['displayName']          as Map<String, dynamic>?;
    final openingHours    = json['currentOpeningHours']  as Map<String, dynamic>?;
    final regularHours    = json['regularOpeningHours']  as Map<String, dynamic>?;

    return PlaceModel(
      placeId:             json['id'] as String? ?? '',
      name:                displayName?['text'] as String? ?? 'Unknown',
      lat:                 (location?['latitude']  as num?)?.toDouble() ?? 0.0,
      lng:                 (location?['longitude'] as num?)?.toDouble() ?? 0.0,
      rating:              (json['rating'] as num?)?.toDouble(),
      userRatingsTotal:    (json['userRatingCount'] as num?)?.toInt(),
      openNow:             openingHours?['openNow'] as bool?,
      types:               (json['types'] as List<dynamic>?)?.cast<String>() ?? const [],
      priceLevel:          _parsePriceLevel(json['priceLevel'] as String?),
      openingWeekdayText:  (regularHours?['weekdayDescriptions'] as List<dynamic>?)?.cast<String>() ?? const [],
    );
  }

  /// Maps the New Places API `priceLevel` string enum to the legacy 0–4
  /// integer so the rest of the app (price pill rendering) stays unchanged.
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

  @override
  String toString() {
    final dist = distanceKm != null
        ? '${distanceKm!.toStringAsFixed(2)} km'
        : '?';
    final status = openNow == null ? 'UNKNOWN' : (openNow! ? 'OPEN' : 'CLOSED');
    final r = rating != null ? '⭐ ${rating!.toStringAsFixed(1)} ($userRatingsTotal)' : 'no rating';
    return '$name | $r | $status | $dist';
  }
}
