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

  /// Places types fanned out in parallel to guarantee each pillar is
  /// represented in the results.
  ///
  /// A single unscoped Places Nearby call ranks by prominence, which in
  /// many areas surfaces offices / hardware stores / logistics firms ahead
  /// of the cafés, restaurants, bars, and museums the Discovery pillars
  /// actually care about. Querying each pillar's anchor types directly
  /// and merging by `placeId` sidesteps that bias.
  static const List<String> pillarTypes = [
    'restaurant',
    'cafe',
    'bar',
    'night_club',
    'museum',
    'tourist_attraction',
    'art_gallery',
  ];

  /// Search radius in metres — matches the "walkable neighbourhood" scope
  /// surfaced in the Nearby Places sheet. The AR layer downselects this set
  /// to the closest anchors within [kMaxBeaconRenderMeters] (see
  /// [ArSessionService]); the full set is what populates the list UI.
  static const int defaultRadiusMeters = 500;

  /// Upper bound on POIs returned per fetch. Sized for a 500 m walkable
  /// radius; Places Nearby Search paging will typically return fewer. The AR
  /// layer further caps its on-screen anchors via [kMaxActiveBeacons].
  static const int maxPois = 60;

  /// Movement threshold in km that triggers a full cache wipe.
  static const double invalidateAfterKm = 1.0;

  NearbyPoiService({required PlacesService places, required PoiCache cache})
    : _places = places,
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

    debugPrint(
      '[NearbyPoiService] cache miss — fanning out Places Nearby Search '
      '(${pillarTypes.length} types, radius=$defaultRadiusMeters m)',
    );

    // Fan out one Places Nearby call per pillar type in parallel. We
    // swallow individual failures so a single bad request (e.g. 429) doesn't
    // starve the whole batch; the merged result is whatever succeeded.
    final batches = await Future.wait(
      pillarTypes.map((t) async {
        try {
          return await _places.fetchNearby(
            lat: lat,
            lng: lng,
            radiusMeters: defaultRadiusMeters,
            type: t,
          );
        } catch (e) {
          debugPrint('[NearbyPoiService] Places($t) failed: $e');
          return const <PlaceModel>[];
        }
      }),
      eagerError: false,
    );

    // Merge by placeId so a POI tagged with two pillar types isn't counted
    // twice.
    final merged = <String, PlaceModel>{};
    for (final batch in batches) {
      for (final p in batch) {
        if (p.placeId.isEmpty) continue;
        merged[p.placeId] = p;
      }
    }

    if (merged.isEmpty) {
      debugPrint('[NearbyPoiService] fan-out returned 0 POIs');
      return const [];
    }

    final sorted = merged.values.toList()
      ..sort((a, b) => (a.distanceKm ?? 0).compareTo(b.distanceKm ?? 0));
    final topN = sorted.take(maxPois).toList();

    await _cache.updateOrigin(lat, lng);
    final now = DateTime.now();
    await _cache.putAll(
      topN.map(
        (p) => CachedPoi(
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
        ),
      ),
    );

    debugPrint('[NearbyPoiService] persisted ${topN.length} POIs to cache');
    return topN.map(ArPoi.fromPlaceModel).toList();
  }
}
