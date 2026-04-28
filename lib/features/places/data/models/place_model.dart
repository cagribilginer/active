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
  });

  final String placeId;
  final String name;
  final double lat;
  final double lng;
  final double? rating;
  final int? userRatingsTotal;

  /// `true` / `false` when the API supplied `opening_hours.open_now`;
  /// `null` when the venue has no hours data (common for newly-listed places).
  final bool? openNow;

  /// Google Place types — used by AR layer to derive a category label.
  final List<String> types;

  /// Google "price_level" 0–4, when present.
  final int? priceLevel;

  /// Distance from the user's location, populated after fetching.
  final double? distanceKm;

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
  );

  factory PlaceModel.fromJson(Map<String, dynamic> json) {
    final geometry = json['geometry'] as Map<String, dynamic>?;
    final location = geometry?['location'] as Map<String, dynamic>?;
    final openingHours = json['opening_hours'] as Map<String, dynamic>?;

    return PlaceModel(
      placeId: json['place_id'] as String? ?? '',
      name: json['name'] as String? ?? 'Unknown',
      lat: (location?['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (location?['lng'] as num?)?.toDouble() ?? 0.0,
      rating: (json['rating'] as num?)?.toDouble(),
      userRatingsTotal: (json['user_ratings_total'] as num?)?.toInt(),
      openNow: openingHours?['open_now'] as bool?,
      types: (json['types'] as List<dynamic>?)?.cast<String>() ?? const [],
      priceLevel: (json['price_level'] as num?)?.toInt(),
    );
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
