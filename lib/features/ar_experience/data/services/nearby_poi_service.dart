import 'package:flutter/foundation.dart';

import 'package:active/features/ar_experience/data/models/cached_poi.dart';
import 'package:active/features/ar_experience/data/services/poi_cache.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';
import 'package:active/features/places/data/models/place_model.dart';
import 'package:active/features/places/data/services/places_service.dart';
import 'package:active/features/places/domain/place_category.dart';

/// Light-weight AR-ready POI record.  Built from either a fresh Places result
/// or a cached [CachedPoi] record — the AR layer doesn't care which.
class ArPoi {
  final String placeId;
  final String name;
  final double lat;
  final double lng;
  final double? rating;
  final int? userRatingsTotal;
  final bool? openNow;
  final List<String> types;
  final int? priceLevel;
  final double? distanceKm;

  const ArPoi({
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

  factory ArPoi.fromPlaceModel(PlaceModel m) => ArPoi(
        placeId: m.placeId,
        name: m.name,
        lat: m.lat,
        lng: m.lng,
        rating: m.rating,
        userRatingsTotal: m.userRatingsTotal,
        openNow: m.openNow,
        types: m.types,
        priceLevel: m.priceLevel,
        distanceKm: m.distanceKm,
      );

  factory ArPoi.fromCache(CachedPoi c, {double? distanceKm}) => ArPoi(
        placeId: c.placeId,
        name: c.name,
        lat: c.lat,
        lng: c.lng,
        rating: c.rating,
        userRatingsTotal: c.userRatingsTotal,
        openNow: c.openNow,
        types: c.types,
        priceLevel: c.priceLevel,
        distanceKm: distanceKm,
      );

  PlaceCategory get category => PlaceCategory.fromTypes(types);

  /// Very rough proxy — Places doesn't expose live crowd density, so we
  /// approximate from `userRatingsTotal` as a popularity signal.
  String get estimatedCrowdLevel {
    final n = userRatingsTotal ?? 0;
    if (n >= 1000) return 'High';
    if (n >= 200) return 'Moderate';
    return 'Low';
  }
}

/// Fetches real-world POIs around the user using Google Places Nearby Search,
/// transparently backed by [PoiCache] (24 h freshness, >1 km movement
/// invalidation).
class NearbyPoiService {
  final PlacesService _places;
  final PoiCache _cache;

  /// Places type filter — "point_of_interest" gives a broad walkable mix
  /// (shops, cafés, landmarks) without the noise of "establishment".
  static const String defaultType = 'point_of_interest';

  /// Search radius in metres — matches the spec's "walkable AR scene" scope.
  /// Kept intentionally tight so the Places query only returns POIs the AR
  /// layer could actually render (see [kMaxBeaconRenderMeters]).
  static const int defaultRadiusMeters = 100;

  /// Max billboards per session.  SceneKit handles more, but past ~15 the
  /// tap hit-testing and battery cost start to bite.
  static const int maxPois = 15;

  /// Movement threshold in km that triggers a full cache wipe.
  static const double invalidateAfterKm = 1.0;

  NearbyPoiService({
    required PlacesService places,
    required PoiCache cache,
  })  : _places = places,
        _cache = cache;

  /// Returns up to [maxPois] POIs around ([lat], [lng]).
  ///
  /// Flow:
  ///   1. Invalidate the cache if the device has moved >[invalidateAfterKm]
  ///      from the last recorded origin.
  ///   2. If a fresh set exists within [defaultRadiusMeters], return it.
  ///   3. Otherwise hit Places Nearby Search, persist each result, update the
  ///      origin, and return the top N by distance.
  Future<List<ArPoi>> fetchAround({
    required double lat,
    required double lng,
  }) async {
    await _cache.invalidateIfMovedMoreThan(
      km: invalidateAfterKm,
      fromLat: lat,
      fromLng: lng,
    );

    final cached = _cache.getAllFresh(
      nearLat: lat,
      nearLng: lng,
      radiusMeters: defaultRadiusMeters,
    );
    if (cached.isNotEmpty) {
      debugPrint('[NearbyPoiService] cache hit — ${cached.length} POIs');
      return cached.take(maxPois).map((c) {
        final km = haversineDistance(lat, lng, c.lat, c.lng) / 1000.0;
        return ArPoi.fromCache(c, distanceKm: km);
      }).toList();
    }

    debugPrint('[NearbyPoiService] cache miss — calling Places Nearby Search');
    final List<PlaceModel> fresh;
    try {
      fresh = await _places.fetchNearby(
        lat: lat,
        lng: lng,
        radiusMeters: defaultRadiusMeters,
      );
    } catch (e) {
      debugPrint('[NearbyPoiService] Places call failed: $e');
      rethrow;
    }

    final sorted = [...fresh]
      ..sort((a, b) => (a.distanceKm ?? 0).compareTo(b.distanceKm ?? 0));
    final topN = sorted
        .where((p) => p.placeId.isNotEmpty)
        .take(maxPois)
        .toList();

    await _cache.updateOrigin(lat, lng);
    final now = DateTime.now();
    await _cache.putAll(topN.map((p) => CachedPoi(
          placeId: p.placeId,
          name: p.name,
          lat: p.lat,
          lng: p.lng,
          rating: p.rating,
          userRatingsTotal: p.userRatingsTotal,
          openNow: p.openNow,
          types: p.types,
          priceLevel: p.priceLevel,
          cachedAt: now,
        )));

    debugPrint('[NearbyPoiService] persisted ${topN.length} POIs to cache');
    return topN.map(ArPoi.fromPlaceModel).toList();
  }
}
